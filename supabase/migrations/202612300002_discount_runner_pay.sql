create or replace function public.swift_region_quote_base_delivery(p_items jsonb,p_coordinates text)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare q jsonb;r public.swift_delivery_fee_settings;n integer;normal integer;fee integer;offered integer;active boolean:=false;store_count integer;store_key text;store_fee numeric;
begin
 q:=public.swift_region_quote_before_admin_fees(p_items,p_coordinates);
 select * into r from public.swift_delivery_fee_settings where zone_id=q->>'zone_id';
 n:=coalesce((q->>'pickup_count')::integer,(select count(distinct case when nullif(i->>'offer_id','') is not null then 'offer:'||(i->>'offer_id') when i->>'category'=any(array['Snack','Drink','Household','Hygiene','Vegetables','Treats']) then 'Snack' else i->>'category' end)::integer from jsonb_array_elements(p_items)i));n:=greatest(1,n);
 normal:=(q->>'fee_cents')::int;
 if r.custom_enabled then normal:=r.base_cents+greatest(n-1,0)*r.stop_cents;end if;
 select count(distinct k)::int,min(k) into store_count,store_key from(select case when i->>'category'=any(array['Snack','Drink','Household','Hygiene','Vegetables','Treats']) then 'Snack' else i->>'category' end k from jsonb_array_elements(p_items)i)s;
 if store_count=1 and (store_key<>'Snack' or q->>'zone_id'='orange-walk') then select d.fee into store_fee from public.swift_merchant_delivery d where d.category=store_key;if store_fee is not null then normal:=round(store_fee*100)::int;end if;end if;
 fee:=normal;offered:=r.offer_base_cents+greatest(n-1,0)*r.offer_stop_cents;
 if coalesce(r.offer_enabled and (r.offer_ends_at is null or now()<r.offer_ends_at) and offered<normal,false) then fee:=offered;active:=true;end if;
 return q||jsonb_build_object('fee_cents',fee,'normal_fee_cents',normal,'savings_cents',normal-fee,'offer_active',active,'pickup_count',n,'store_count',store_count,'pricing_kind',case when active then 'area_delivery_offer' when store_fee is not null then 'store_override' when r.custom_enabled then 'area_custom' else 'standard_route' end,'pricing_version','admin-discounts-20261230','admin_pricing_version','20261230','offer_ends_at',case when active then r.offer_ends_at end,'fee_settings_updated_at',r.updated_at,
 'base_fee_cents',case when active then r.offer_base_cents when store_fee is not null then normal when r.custom_enabled then r.base_cents else (q->>'base_fee_cents')::int end,
 'extra_stop_fee_cents',case when active then (n-1)*r.offer_stop_cents when store_fee is not null then 0 when r.custom_enabled then (n-1)*r.stop_cents else (q->>'extra_stop_fee_cents')::int end);
end; $$;
CREATE OR REPLACE FUNCTION public.swift_dispatch_run(p_request_id uuid, p_customer_name text, p_phone text, p_brief text, p_location text, p_payment_method text, p_kind text, p_tip numeric, p_stops jsonb, p_details jsonb DEFAULT '{}'::jsonb)
 RETURNS orders
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare r public.orders;base numeric;n integer;stop jsonb;details jsonb;target_zone text;zone_fee numeric;gift_snapshot jsonb;gift_pin text;
begin
 if public.swift_worker_kind() is distinct from 'admin' then raise exception 'Administrator access required' using errcode='42501';end if;
 if p_request_id is null then raise exception 'Dispatch request ID required';end if;
 if length(trim(coalesce(p_brief,''))) not between 1 and 15000 or strpos(p_brief,'[SWIFTSHOP_DETAILS]')>0 then raise exception 'Enter a valid run brief';end if;
 perform pg_advisory_xact_lock(hashtext('dispatch:'||p_request_id));
 select * into r from public.orders where dispatch_request_id=p_request_id;
 if found then return r;end if;
 if p_kind is null or p_kind not in('pickup_dropoff','shopping_list','multiple_pickups') or p_tip is null or p_tip<0 or p_tip>1000 or p_tip<>round(p_tip,2) then raise exception 'Invalid run type or SwiftShop tip';end if;
 if jsonb_typeof(p_stops) is distinct from 'array' then raise exception 'Add pickup and drop-off stops';end if;
 n:=jsonb_array_length(p_stops);
 if n<2 or n>8 or (p_kind<>'multiple_pickups' and n<>2) or (p_kind='multiple_pickups' and n<3) then raise exception 'Add the required pickups and one final drop-off';end if;
 for stop in select value from jsonb_array_elements(p_stops) loop
  if jsonb_typeof(stop->'location') is distinct from 'string' or length(trim(stop->>'location')) not between 3 and 500 or length(trim(coalesce(stop->>'label',''))) not between 1 and 150 then raise exception 'Each stop needs a name and address or coordinates';end if;
 end loop;
 base:=case p_kind when 'shopping_list' then 5 when 'multiple_pickups' then 6 else 3.5 end;
 if nullif(p_details->>'customer_tracking_id','') is not null then select zone_id,coalesce(case when snapshot->'delivery_pricing'->>'admin_pricing_version'='20261230' then (snapshot->'delivery_pricing'->>'normal_fee_cents')::numeric/100 end,(snapshot->>'delivery_fee')::numeric) into target_zone,zone_fee from public.customer_order_tracking where id=(p_details->>'customer_tracking_id')::uuid;end if;
 target_zone:=coalesce(target_zone,nullif(p_details->>'service_zone',''),'orange-walk');
 if nullif(p_details->>'customer_tracking_id','') is not null then
  select snapshot into gift_snapshot from public.customer_order_tracking where id=(p_details->>'customer_tracking_id')::uuid;
  if jsonb_typeof(gift_snapshot->'gift')='object' then
   gift_pin:=gift_snapshot->>'customer_location';
   if coalesce(gift_pin,'')!~'^-?[0-9]+([.][0-9]+)?[ ]*,[ ]*-?[0-9]+([.][0-9]+)?$' then raise exception 'Gift recipient pin is missing. Confirm the saved delivery location before dispatch.';end if;
   p_stops:=jsonb_set(p_stops,array[(n-1)::text,'location'],to_jsonb(gift_pin));
   if strpos(p_location,'destination=')>0 then
    p_location:=regexp_replace(p_location,'([?&]destination=)[^&]*',E'\\1'||replace(gift_pin,',','%2C'));
   else p_location:=gift_pin;end if;
   p_details:=p_details||jsonb_build_object('gift',gift_snapshot->'gift','sender_name',gift_snapshot->>'sender_name','dropoff_location',gift_pin);
  end if;
 end if;
 if zone_fee is null then zone_fee:=public.swift_region_dispatch_quote(target_zone,p_stops);end if;
 if zone_fee is not null then base:=zone_fee;end if;

 details:=p_details||jsonb_build_object('route_type','delivery','pickup_location',p_stops->0->>'location','dropoff_location',p_location);
 perform set_config('swiftshop.dispatch_v2',jsonb_build_object('delivery_fee',base,'zone_id',target_zone,'kind',p_kind,'tip_cents',round(p_tip*100),'stops',p_stops,'request_id',p_request_id)::text,true);
 r:=public.dispatch_run(p_customer_name,p_phone,p_brief||E'\n[SWIFTSHOP_DETAILS]'||details::text,p_location,base+p_tip,'Standard',p_payment_method);
 perform set_config('swiftshop.dispatch_v2','',true);
 insert into public.run_events(order_reference,actor_id,event_type,detail) values(r.order_id,auth.uid(),'route_configured',jsonb_build_object('kind',p_kind,'customer_delivery_fee',base,'swift_tip',p_tip,'stops',n));
 return r;
end; $function$
;
CREATE OR REPLACE FUNCTION public.swift_dispatch_fee_preview(p_zone text, p_stops jsonb, p_tracking uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare fee numeric;t public.customer_order_tracking;
begin
 if not public.swift_region_admin() then raise exception 'Administrator access required' using errcode='42501';end if;
 if p_tracking is not null then
  select * into t from public.customer_order_tracking where id=p_tracking;
  if not found or t.zone_id is distinct from p_zone then raise exception 'Choose the customer order district';end if;
  fee:=coalesce(case when t.snapshot->'delivery_pricing'->>'admin_pricing_version'='20261230' then (t.snapshot->'delivery_pricing'->>'normal_fee_cents')::numeric/100 end,nullif(t.snapshot->>'delivery_fee','')::numeric);
  if fee is not null and fee>=0 then return jsonb_build_object('fee_cents',round(fee*100),'checkout_locked',true,'breakdown',t.snapshot->'delivery_pricing');end if;
 end if;
 fee:=public.swift_region_dispatch_quote(p_zone,p_stops);
 return jsonb_build_object('fee_cents',round(fee*100),'checkout_locked',false);
end; $function$
;
