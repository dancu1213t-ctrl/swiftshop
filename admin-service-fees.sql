create schema if not exists swift_pricing_private;
revoke all on schema swift_pricing_private from public,anon,authenticated;
create table swift_pricing_private.service_rates(zone_id text not null references public.swift_service_zones(id),service text not null check(service in('courier','ride')),data jsonb not null,updated_at timestamptz not null default now(),updated_by uuid references auth.users(id),primary key(zone_id,service));
alter table swift_pricing_private.service_rates enable row level security;
revoke all on swift_pricing_private.service_rates from public,anon,authenticated;
create function swift_pricing_private.rates(z text,s text) returns jsonb language sql stable set search_path='' as $$
 select coalesce((select data from swift_pricing_private.service_rates where zone_id=z and service=s),case when s='courier' then '{"enabled":false,"low_cents":500,"mid_cents":600,"high_cents":700,"first_miles":1.3,"second_miles":1.5}'::jsonb else '{"enabled":false,"base_cents":500,"included_miles":0.75,"step_miles":0.25,"step_cents":75,"return_cents":50}'::jsonb end)
$$;
revoke all on function swift_pricing_private.rates(text,text) from public,anon,authenticated;
create function public.swift_admin_service_fees(p_zone text,p_service text,p_data jsonb default null) returns jsonb language plpgsql security definer set search_path='' as $$
declare z text:=public.swift_admin_effective_zone(p_zone);k text;
begin
 if z is null then raise exception 'Choose one service area';end if;
 if p_service not in('courier','ride') or p_service is null then raise exception 'Choose Courier or SwiftRide';end if;
 if p_data is not null then
 if jsonb_typeof(p_data->'enabled') is distinct from 'boolean' then raise exception 'Choose the fee toggle';end if;
 foreach k in array case when p_service='courier' then array['low_cents','mid_cents','high_cents'] else array['base_cents','step_cents','return_cents'] end loop
 if jsonb_typeof(p_data->k) is distinct from 'number' or (p_data->>k)::numeric<>trunc((p_data->>k)::numeric) or (p_data->>k)::numeric not between 0 and 100000 then raise exception 'Use valid amounts with at most two decimal places';end if;end loop;
 if p_service='courier' then
 if jsonb_typeof(p_data->'first_miles') is distinct from 'number' or jsonb_typeof(p_data->'second_miles') is distinct from 'number' or not ((p_data->>'first_miles')::numeric>0 and (p_data->>'second_miles')::numeric>(p_data->>'first_miles')::numeric and (p_data->>'second_miles')::numeric<=100) or not ((p_data->>'low_cents')::numeric<=(p_data->>'mid_cents')::numeric and (p_data->>'mid_cents')::numeric<=(p_data->>'high_cents')::numeric) then raise exception 'Use increasing distance boundaries and non-decreasing tier fees';end if;
 else
 if jsonb_typeof(p_data->'included_miles') is distinct from 'number' or jsonb_typeof(p_data->'step_miles') is distinct from 'number' or not ((p_data->>'included_miles')::numeric between 0 and 100 and (p_data->>'step_miles')::numeric between 0.01 and 100 and (p_data->>'base_cents')::int>=50) then raise exception 'Base fare must cover the BZ$0.50 booking fee; distance step must be positive';end if;
 end if;
 perform pg_advisory_xact_lock(hashtextextended(z||':'||p_service||':rates',0));
 insert into swift_pricing_private.service_rates(zone_id,service,data,updated_by) values(z,p_service,p_data,auth.uid()) on conflict(zone_id,service) do update set data=excluded.data,updated_at=now(),updated_by=auth.uid();
 if p_service='ride' then update public.swiftride_pricing_quotes set expires_at=least(expires_at,now()) where ride_id is null and public.swift_zone_at((booking->>'p_pickup_lat')::float8,(booking->>'p_pickup_lng')::float8)=z;end if;
 insert into public.swift_region_audit(actor_id,action,entity,detail) values(auth.uid(),'service_fees',z,jsonb_build_object('service',p_service,'rates',p_data));
 end if;
 return swift_pricing_private.rates(z,p_service);
end $$;
revoke all on function public.swift_admin_service_fees(text,text,jsonb) from public,anon;
grant execute on function public.swift_admin_service_fees(text,text,jsonb) to authenticated;
create function swift_pricing_private.ride_rate_quote() returns trigger language plpgsql security definer set search_path='' as $$
declare r jsonb;z text;
begin
 z:=public.swift_zone_at((new.booking->>'p_pickup_lat')::float8,(new.booking->>'p_pickup_lng')::float8);
 r:=swift_pricing_private.rates(z,'ride');
 if coalesce((r->>'enabled')::boolean,false) then
 new.standard_fare:=((r->>'base_cents')::numeric+ceil(greatest(0,new.road_miles-(r->>'included_miles')::numeric)/(r->>'step_miles')::numeric-0.000000001)*(r->>'step_cents')::numeric)/100;
 new.return_allowance:=round(coalesce(new.return_miles,0)*(r->>'return_cents')::numeric)/100;
 new.rounding_adjustment:=0;
 end if;return new;
end $$;
revoke all on function swift_pricing_private.ride_rate_quote() from public,anon,authenticated;
create trigger admin_service_ride_quote before insert on public.swiftride_pricing_quotes for each row execute function swift_pricing_private.ride_rate_quote();

CREATE OR REPLACE FUNCTION public.swift_courier_quote(p_pickup jsonb, p_dropoff jsonb, p_zone text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare a float8;b float8;c float8;d float8;meters float8;miles float8;fee integer;r jsonb;
begin
 if jsonb_typeof(p_pickup->'lat') is distinct from 'number' or jsonb_typeof(p_pickup->'lng') is distinct from 'number' or jsonb_typeof(p_dropoff->'lat') is distinct from 'number' or jsonb_typeof(p_dropoff->'lng') is distinct from 'number' then raise exception 'Confirm both map pins';end if;
 a:=(p_pickup->>'lat')::float8;b:=(p_pickup->>'lng')::float8;c:=(p_dropoff->>'lat')::float8;d:=(p_dropoff->>'lng')::float8;
 if not(a between -90 and 90 and b between -180 and 180 and c between -90 and 90 and d between -180 and 180) then raise exception 'Invalid map pins';end if;
 if p_zone is null or public.swift_zone_at(a,b) is distinct from p_zone or public.swift_zone_at(c,d) is distinct from p_zone then raise exception 'Both pins must be inside your selected active service area';end if;
 meters:=6371000*2*asin(sqrt(least(1.0,power(sin(radians(c-a)/2),2)+cos(radians(a))*cos(radians(c))*power(sin(radians(d-b)/2),2))));
 if meters<1 then raise exception 'Pickup and delivery must be different entrances';end if;
 miles:=meters/1609.344;fee:=case when miles>1.5 then 700 when miles>1.3 then 600 else 500 end;
 r:=swift_pricing_private.rates(p_zone,'courier');if coalesce((r->>'enabled')::boolean,false) then fee:=case when miles>(r->>'second_miles')::float8 then (r->>'high_cents')::int when miles>(r->>'first_miles')::float8 then (r->>'mid_cents')::int else (r->>'low_cents')::int end;end if;
 return jsonb_build_object('fee_cents',fee,'distance_meters',round(meters::numeric),'distance_miles',round(miles::numeric,3),'zone_id',p_zone,'distance_basis','pin_to_pin');
end $function$
;