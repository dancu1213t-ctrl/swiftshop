create or replace function swift_pricing_private.package_config(z text) returns jsonb language sql stable set search_path='' as $$
select '{"base_cents":400,"max_cents":650,"fragile_cents":150,"drinks_cents":100,"threshold_miles":1.7,"addon_cents":150}'::jsonb || coalesce((select data from swift_pricing_private.courier_packages where zone_id=z),'{}'::jsonb)
$$;
create or replace function swift_pricing_private.package_price(p jsonb,miles numeric,c jsonb) returns jsonb language plpgsql immutable set search_path='' as $$
declare handling text:=coalesce(p->>'handling','non_fragile');base integer;extra integer;care integer;total integer;discount integer;
begin
if handling not in('fragile','non_fragile','includes_drinks') then raise exception 'Choose Fragile, Non-Fragile or Includes Drinks';end if;
base:=(c->>'base_cents')::int;extra:=case when miles>(c->>'threshold_miles')::numeric then (c->>'addon_cents')::int else 0 end;
care:=case handling when 'fragile' then (c->>'fragile_cents')::int when 'includes_drinks' then (c->>'drinks_cents')::int else 0 end;
total:=least((c->>'max_cents')::int,base+extra+care);discount:=base+extra+care-total;
return jsonb_build_object('tier',handling,'handling',handling,'base_cents',base,'handling_cents',care,'long_distance_cents',extra,'cap_discount_cents',discount,'max_cents',c->'max_cents','threshold_miles',c->'threshold_miles','fee_cents',total,'pricing_mode','package','rules',c);
end $$;
create or replace function public.swift_admin_courier_packages(p_zone text,p_data jsonb default null) returns jsonb language plpgsql security definer set search_path='' as $$
declare z text:=public.swift_admin_effective_zone(p_zone);k text;c jsonb;
begin
if z is null then raise exception 'Choose one service area';end if;
if p_data is not null then
c:=swift_pricing_private.package_config(z)||p_data;
foreach k in array array['base_cents','max_cents','fragile_cents','drinks_cents','addon_cents'] loop
if jsonb_typeof(c->k) is distinct from 'number' or (c->>k)::numeric<>trunc((c->>k)::numeric) or (c->>k)::numeric not between 0 and 100000 then raise exception 'Use valid whole-cent prices';end if;end loop;
if jsonb_typeof(c->'threshold_miles') is distinct from 'number' or (c->>'threshold_miles')::numeric not between .01 and 100 or (c->>'base_cents')::int>(c->>'max_cents')::int then raise exception 'Use a positive distance threshold and a maximum at least the base fare';end if;
insert into swift_pricing_private.courier_packages(zone_id,data,updated_by) values(z,c,auth.uid()) on conflict(zone_id) do update set data=excluded.data,updated_by=excluded.updated_by,updated_at=now();
insert into public.swift_region_audit(actor_id,action,entity,detail) values(auth.uid(),'courier_packages',z,c);
end if;
return swift_pricing_private.package_config(z);
end $$;
