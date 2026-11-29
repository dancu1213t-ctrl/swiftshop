create schema if not exists swift_admin_history;
revoke all on schema swift_admin_history from public,anon,authenticated;
create table swift_admin_history.archived_operations(kind text not null check(kind in('delivery','ride')),record_id text not null,zone_id text not null references public.swift_service_zones(id),archived_at timestamptz not null default now(),archived_by uuid not null references auth.users(id),primary key(kind,record_id));
create index archived_operations_zone on swift_admin_history.archived_operations(zone_id,archived_at);
alter table swift_admin_history.archived_operations enable row level security;
revoke all on swift_admin_history.archived_operations from public,anon,authenticated;
create function public.swift_admin_area_history_reset(p_zone text,p_before timestamptz default null,p_confirm text default null) returns jsonb language plpgsql security definer set search_path='' as $$
declare z text:=public.swift_admin_effective_zone(p_zone);name text;cutoff timestamptz:=coalesce(p_before,now());orders_count int;rides_count int;active_count int;cleared_orders int;cleared_rides int;
begin
 if z is null then raise exception 'Select one service area. All-area reset is not allowed';end if;
 select s.name into name from public.swift_service_zones s where id=z;
 if cutoff>now() or cutoff<now()-interval '15 minutes' then raise exception 'Preview expired. Open a fresh preview';end if;
 perform pg_advisory_xact_lock(hashtextextended(z||':history-reset',0));
 select count(*) into orders_count from public.customer_order_tracking t where t.zone_id=z and t.phase in('delivered','cancelled') and t.updated_at<=cutoff and not exists(select 1 from swift_admin_history.archived_operations a where a.kind='delivery' and a.record_id=t.id::text);
 select count(*) into rides_count from public.swiftride_orders t join swift_admin_reporting.ride_facts f on f.id=t.id where f.zone_id=z and t.status in('completed','cancelled') and t.updated_at<=cutoff and not exists(select 1 from swift_admin_history.archived_operations a where a.kind='ride' and a.record_id=t.id::text);
 select (select count(*) from public.customer_order_tracking where zone_id=z and phase not in('delivered','cancelled'))+(select count(*) from swift_admin_reporting.ride_facts where zone_id=z and status not in('completed','cancelled')) into active_count;
 if p_confirm is not null then
 if p_before is null or p_confirm is distinct from 'DELETE '||name then raise exception 'Type DELETE followed by the exact area name';end if;
 insert into swift_admin_history.archived_operations(kind,record_id,zone_id,archived_by) select 'delivery',t.id::text,z,auth.uid() from public.customer_order_tracking t where t.zone_id=z and t.phase in('delivered','cancelled') and t.updated_at<=cutoff on conflict do nothing;get diagnostics cleared_orders=row_count;
 insert into swift_admin_history.archived_operations(kind,record_id,zone_id,archived_by) select 'ride',t.id::text,z,auth.uid() from public.swiftride_orders t join swift_admin_reporting.ride_facts f on f.id=t.id where f.zone_id=z and t.status in('completed','cancelled') and t.updated_at<=cutoff on conflict do nothing;get diagnostics cleared_rides=row_count;
 insert into public.swift_region_audit(actor_id,action,entity,detail) values(auth.uid(),'area_history_reset',z,jsonb_build_object('before',cutoff,'delivery_orders',cleared_orders,'rides',cleared_rides,'financial_records_preserved',true));
 end if;
 return jsonb_build_object('zone_id',z,'area_name',name,'before',cutoff,'confirmation','DELETE '||name,'delivery_orders',orders_count,'rides',rides_count,'active_kept',active_count,'cleared_orders',cleared_orders,'cleared_rides',cleared_rides);
end $$;
revoke all on function public.swift_admin_area_history_reset(text,timestamptz,text) from public,anon;
grant execute on function public.swift_admin_area_history_reset(text,timestamptz,text) to authenticated;

CREATE OR REPLACE FUNCTION public.swift_admin_portal_snapshot_internal(p_zone text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
 perform public.swift_admin_portal_access();
 if p_zone is not null and not exists(select 1 from public.swift_service_zones where id=p_zone) then raise exception 'Choose a service area';end if;
 return jsonb_build_object('updated_at',now(),'orders',coalesce((select jsonb_agg(to_jsonb(x) order by created_at desc) from (select r.id,r.phase,r.zone_id,r.created_at,r.updated_at,r.linked_order_id,r.runner_id,p.display_name runner_name,r.snapshot from public.customer_order_tracking r left join public.profiles p on p.id=r.runner_id where (p_zone is null or r.zone_id=p_zone) and (r.phase not in('delivered','cancelled') or not exists(select 1 from swift_admin_history.archived_operations a where a.kind='delivery' and a.record_id=r.id::text)) and (r.created_at>now()-interval '30 days' or r.phase not in('delivered','cancelled')) order by r.created_at desc limit 200)x),'[]'),'runs',coalesce((select jsonb_agg(to_jsonb(x)) from (select o.order_id,o.customer_name,o.status,o.run_kind,o.zone_id,o.assigned_runner_id,p.display_name runner_name,o.timestamp,o.customer_tracking_id,o.customer_total from public.orders o left join public.profiles p on p.id=o.assigned_runner_id where (p_zone is null or o.zone_id=p_zone) and o.status not in('Delivered','Cancelled') order by o.timestamp desc limit 200)x),'[]'));
end $function$
;
CREATE OR REPLACE FUNCTION public.swift_admin_portal_rides_before_wait_fee(p_zone text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare z text:=public.swift_admin_effective_zone(p_zone);
begin return coalesce((select jsonb_agg(to_jsonb(x) order by created_at desc) from(
 select id,customer_name,status,zone_id,driver_id,created_at,pickup_label,dropoff_label,
 fare_cents/100.0 total_fare,case when status='completed' then driver_cents/100.0 end driver_earnings,
 case when status='completed' then commission_cents/100.0 end swiftshop_income,fare_source,fare_cents is null fare_missing
 from swift_admin_reporting.ride_facts where (z is null or zone_id=z) and (status not in('completed','cancelled') or not exists(select 1 from swift_admin_history.archived_operations a where a.kind='ride' and a.record_id=ride_facts.id::text)) and (created_at>now()-interval '30 days' or status not in('completed','cancelled')) order by created_at desc limit 100)x),'[]');end $function$
;