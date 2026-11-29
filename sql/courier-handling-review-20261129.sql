create or replace function public.swift_admin_courier_tier_review(p_id uuid,p_tier text,p_reason text,p_apply boolean default false) returns jsonb language plpgsql security definer set search_path='' as $$
declare t public.customer_order_tracking;o public.orders;z text;q jsonb;c jsonb;fee integer;review jsonb;
begin
select * into t from public.customer_order_tracking where id=p_id for update;
if not found or t.snapshot->>'courier_service' is distinct from 'true' then raise exception 'Courier booking not found';end if;
z:=public.swift_admin_effective_zone(t.snapshot->>'service_zone');
if z is distinct from t.snapshot->>'service_zone' then raise exception 'Service area access required' using errcode='42501';end if;
if p_tier is null or p_tier not in('fragile','non_fragile','includes_drinks') or length(trim(coalesce(p_reason,''))) not between 5 and 500 then raise exception 'Choose a tier and record the review reason';end if;
select * into o from public.orders where order_id=t.linked_order_id for update;
q:=t.snapshot->'courier_quote';c:=swift_pricing_private.package_config(z)||coalesce(q->'rules','{}'::jsonb);
fee:=least((c->>'max_cents')::int,(c->>'base_cents')::int+coalesce((q->>'long_distance_cents')::int,0)+case p_tier when 'fragile' then (c->>'fragile_cents')::int when 'includes_drinks' then (c->>'drinks_cents')::int else 0 end);
review:=jsonb_build_object('tier',p_tier,'reason',trim(p_reason),'reviewed_at',now(),'reviewed_by',auth.uid(),'proposed_fee_cents',fee,'applied',coalesce(p_apply,false));
if p_apply then
if t.phase in('cancelled','delivered') or coalesce(o.next_stop,0)>0 or coalesce(o.is_paid,false) or t.snapshot->>'payment'='SwiftPay' or exists(select 1 from public.swiftpay_payments where kind='delivery' and reference_id=t.id) then raise exception 'This agreed invoice cannot be changed. Record the review only; arrange cancellation and a new customer-approved quote if needed';end if;
if q->>'pricing_mode'='distance_override' then raise exception 'Distance override is active; a package tier does not change that fee';end if;
q:=q||jsonb_build_object('tier',p_tier,'handling',p_tier,'base_cents',(c->>'base_cents')::int,'handling_cents',case p_tier when 'fragile' then (c->>'fragile_cents')::int when 'includes_drinks' then (c->>'drinks_cents')::int else 0 end,'fee_cents',fee,'cap_discount_cents',greatest(0,(c->>'base_cents')::int+coalesce((q->>'long_distance_cents')::int,0)+case p_tier when 'fragile' then (c->>'fragile_cents')::int when 'includes_drinks' then (c->>'drinks_cents')::int else 0 end-fee),'authorized_adjustment',true);
update public.customer_order_tracking set snapshot=snapshot||jsonb_build_object('courier_quote',q,'courier_tier_review',review,'total',fee/100.0,'delivery_fee',fee/100.0),updated_at=now() where id=t.id;
update public.orders set customer_total=fee/100.0,updated_at=now() where order_id=o.order_id;
else update public.customer_order_tracking set snapshot=snapshot||jsonb_build_object('courier_tier_review',review),updated_at=now() where id=t.id;
end if;
insert into public.swift_region_audit(actor_id,action,entity,detail) values(auth.uid(),'courier_tier_review',t.id::text,review);
return review;
end $$;
revoke all on function public.swift_admin_courier_tier_review(uuid,text,text,boolean) from public,anon;
grant execute on function public.swift_admin_courier_tier_review(uuid,text,text,boolean) to authenticated;
CREATE OR REPLACE FUNCTION public.get_customer_tracking(p_id uuid, p_token uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare r jsonb;begin
 r:=public.get_customer_tracking_before_motion(p_id,p_token);
 return r||jsonb_build_object('delivery_progress',swift_tracking_private.progress(p_id),'runner_location',swift_tracking_private.runner_location(p_id),'courier_quote',(select snapshot->'courier_quote' from public.customer_order_tracking where id=p_id),'courier_tier_review',(select snapshot->'courier_tier_review' from public.customer_order_tracking where id=p_id));
end $function$
;
