-- Coordinate-only store edits: existing contact, hours and order records remain untouched.
create table if not exists swift_map_private.store_pin_revision (
 singleton boolean primary key default true check(singleton), revision bigint not null default 1
);
insert into swift_map_private.store_pin_revision(singleton) values(true) on conflict do nothing;
alter table swift_map_private.store_pin_revision enable row level security;
revoke all on swift_map_private.store_pin_revision from public,anon,authenticated;
create or replace function swift_map_private.bump_store_pin_revision() returns trigger
language plpgsql security definer set search_path='' as $$
begin
 if TG_OP='UPDATE' and new.latitude is not distinct from old.latitude and new.longitude is not distinct from old.longitude then return new; end if;
 update swift_map_private.store_pin_revision set revision=revision+1 where singleton;
 return new;
end $$;
revoke all on function swift_map_private.bump_store_pin_revision() from public,anon,authenticated;
drop trigger if exists swift_map_store_coordinates on public.merchant_storefronts;
create trigger swift_map_store_coordinates after insert or update of latitude,longitude on public.merchant_storefronts
for each row execute function swift_map_private.bump_store_pin_revision();

create or replace function public.swift_map_store_pins() returns jsonb
language plpgsql stable security definer set search_path='' as $$
begin
 perform swift_map_private.authorize(true);
 return (select coalesce(jsonb_agg(jsonb_build_object('category',r.category,
 'name',coalesce(nullif(r.display_name,''),r.name,r.category),'logo',r.logo,
 'zone_id',r.zone_id,'status',r.status,'latitude',m.latitude,'longitude',m.longitude)
 order by coalesce(nullif(r.display_name,''),r.name,r.category)),'[]'::jsonb)
 from public.swift_store_registry r join public.merchant_storefronts m on m.category=r.category
 where r.status in ('live','paused'));
end $$;
revoke all on function public.swift_map_store_pins() from public,anon;
grant execute on function public.swift_map_store_pins() to authenticated;

create or replace function public.swift_map_store_pin_save(
 p_category text,p_lat double precision,p_lng double precision,
 p_expected_lat double precision,p_expected_lng double precision,p_request uuid
) returns jsonb language plpgsql security definer set search_path='' as $$
declare saved public.merchant_storefronts; previous swift_map_private.requests;
 request_digest text; result jsonb;
begin
 perform swift_map_private.authorize(true);
 if p_request is null or p_category is null or length(p_category)>200 then raise exception 'Missing store save details';end if;
 if p_lat is null or p_lng is null or not(p_lat between -90 and 90) or not(p_lng between -180 and 180)
 then raise exception 'Enter valid latitude and longitude';end if;
 request_digest:=encode(sha256(convert_to(jsonb_build_array('store-pickup',p_category,p_lat,p_lng,p_expected_lat,p_expected_lng)::text,'UTF8')),'hex');
 -- Same lock order as other Map studio saves; retries cannot overwrite later edits.
 perform pg_advisory_xact_lock(78241963);
 select * into previous from swift_map_private.requests where id=p_request;
 if found then
  if previous.actor<>auth.uid() or previous.digest<>request_digest then raise exception 'Save request does not match';end if;
  return previous.result;
 end if;
 if not exists(select 1 from public.swift_store_registry where category=p_category and status in ('live','paused'))
 then raise exception 'This store is not available for pickup editing';end if;
 select * into saved from public.merchant_storefronts where category=p_category for update;
 if not found then raise exception 'Set up this store before editing its pickup pin';end if;
 if saved.latitude is distinct from p_expected_lat or saved.longitude is distinct from p_expected_lng
 then raise exception 'This store moved since you opened it. Refresh store pins before saving.' using errcode='40001';end if;
 result:=jsonb_build_object('category',p_category,'latitude',p_lat,'longitude',p_lng,
 'previous_latitude',saved.latitude,'previous_longitude',saved.longitude);
 update public.merchant_storefronts set latitude=p_lat,longitude=p_lng where category=p_category;
 insert into swift_map_private.requests(id,actor,digest,result) values(p_request,auth.uid(),request_digest,result);
 return result;
end $$;
revoke all on function public.swift_map_store_pin_save(text,double precision,double precision,double precision,double precision,uuid) from public,anon;
grant execute on function public.swift_map_store_pin_save(text,double precision,double precision,double precision,double precision,uuid) to authenticated;
