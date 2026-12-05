create table public.swift_app_availability (
 scope text primary key,
 zone_id text references public.swift_service_zones(id),
 is_open boolean not null default true,
 message text not null default 'We are closed right now. Please check back soon.',
 updated_at timestamptz not null default now(),
 updated_by uuid references auth.users(id),
 check(scope=coalesce(zone_id,'*')),
 check(length(message)<=300)
);
alter table public.swift_app_availability enable row level security;
revoke all on public.swift_app_availability from public,anon,authenticated;
create function public.swift_app_status(p_zone text default 'orange-walk')
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare g public.swift_app_availability;z public.swift_app_availability;
begin
 if not exists(select 1 from public.swift_service_zones where id=p_zone) then raise exception 'Choose a service area';end if;
 select * into g from public.swift_app_availability where scope='*';
 select * into z from public.swift_app_availability where scope=p_zone;
 return jsonb_build_object('zone_id',p_zone,'is_open',coalesce(g.is_open,true) and coalesce(z.is_open,true),
 'global_open',coalesce(g.is_open,true),'area_open',coalesce(z.is_open,true),
 'message',case when g.is_open=false then g.message else coalesce(z.message,'We are closed right now. Please check back soon.') end);
end $$;
revoke all on function public.swift_app_status(text) from public;
grant execute on function public.swift_app_status(text) to anon,authenticated;
create function public.swift_admin_app_status(p_zone text default null,p_open boolean default null,p_message text default null)
returns jsonb language plpgsql security definer set search_path='' as $$
declare a jsonb:=public.swift_admin_portal_access();z text:=public.swift_admin_effective_zone(p_zone);k text:=coalesce(z,'*');r public.swift_app_availability;
begin
 if p_open is not null then
  if length(coalesce(p_message,''))>300 then raise exception 'Use a message under 300 characters';end if;
  insert into public.swift_app_availability(scope,zone_id,is_open,message,updated_by)
  values(k,z,p_open,coalesce(nullif(trim(p_message),''),'We are closed right now. Please check back soon.'),auth.uid())
  on conflict(scope) do update set is_open=excluded.is_open,message=excluded.message,updated_by=excluded.updated_by,updated_at=now();
  insert into public.swift_region_audit(actor_id,action,entity,detail) values(auth.uid(),'app_availability',k,jsonb_build_object('is_open',p_open,'message',p_message));
 end if;
 select * into r from public.swift_app_availability where scope=k;
 return jsonb_build_object('scope',k,'configured_open',coalesce(r.is_open,true),'message',coalesce(r.message,'We are closed right now. Please check back soon.'),'updated_at',r.updated_at,
 'global_open',coalesce((select is_open from public.swift_app_availability where scope='*'),true));
end $$;
revoke all on function public.swift_admin_app_status(text,boolean,text) from public,anon;
grant execute on function public.swift_admin_app_status(text,boolean,text) to authenticated;
create function public.swift_app_request_guard()
returns trigger language plpgsql security definer set search_path='' as $$
declare s jsonb;
begin
 if tg_table_name='swiftride_orders' then
  if exists(select 1 from public.swiftride_orders where id=new.id) then return new;end if;
 else
  if exists(select 1 from public.customer_order_tracking where id=new.id) then return new;end if;
 end if;
 s:=public.swift_app_status(coalesce(new.zone_id,'orange-walk'));
 if not(s->>'is_open')::boolean then raise exception 'SwiftShop is closed for new requests. %',s->>'message' using errcode='P0001';end if;
 return new;
end $$;
revoke all on function public.swift_app_request_guard() from public,anon,authenticated;
create trigger zz_swift_app_request_guard before insert on public.customer_order_tracking for each row execute function public.swift_app_request_guard();
create trigger zz_swift_app_request_guard before insert on public.swiftride_orders for each row execute function public.swift_app_request_guard();
