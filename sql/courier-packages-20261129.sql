create table if not exists swift_pricing_private.courier_packages(zone_id text primary key references public.swift_service_zones(id),data jsonb not null,updated_by uuid,updated_at timestamptz not null default now());
alter table swift_pricing_private.courier_packages enable row level security;
revoke all on swift_pricing_private.courier_packages from public,anon,authenticated;
create or replace function swift_pricing_private.package_config(z text) returns jsonb language sql stable set search_path='' as $$
select '{"light_cents":375,"standard_cents":500,"heavy_cents":650,"threshold_miles":1.7,"addon_cents":150,"light_kg":2,"standard_kg":10,"standard_bags":2,"max_kg":25}'::jsonb || coalesce((select data from swift_pricing_private.courier_packages where zone_id=z),'{}'::jsonb)
$$;
revoke all on function swift_pricing_private.package_config(text) from public,anon,authenticated;
create or replace function swift_pricing_private.package_price(p jsonb,miles numeric,c jsonb) returns jsonb language plpgsql immutable set search_path='' as $$
declare count_n numeric;weight_n numeric;t text;base integer;extra integer;
begin
if p is null or p='null'::jsonb then t:='standard';
else
if jsonb_typeof(p->'count') is distinct from 'number' or jsonb_typeof(p->'weight_kg') is distinct from 'number' or jsonb_typeof(p->'bulky') is distinct from 'boolean' then raise exception 'Declare package count, total weight and bulk size';end if;
count_n:=(p->>'count')::numeric;weight_n:=(p->>'weight_kg')::numeric;
if count_n<>trunc(count_n) or count_n not between 1 and 50 or weight_n<=0 or weight_n>(c->>'max_kg')::numeric then raise exception 'Package exceeds courier limits. Contact SwiftShop for a bulk booking';end if;
t:=case when (p->>'bulky')::boolean or count_n>(c->>'standard_bags')::numeric or weight_n>(c->>'standard_kg')::numeric then 'heavy' when count_n=1 and weight_n<=(c->>'light_kg')::numeric then 'light' else 'standard' end;
end if;
base:=(c->>(t||'_cents'))::integer;extra:=case when miles>(c->>'threshold_miles')::numeric then (c->>'addon_cents')::integer else 0 end;
return jsonb_build_object('tier',t,'base_cents',base,'long_distance_cents',extra,'threshold_miles',c->'threshold_miles','fee_cents',base+extra,'pricing_mode','package','rules',c);
end $$;
revoke all on function swift_pricing_private.package_price(jsonb,numeric,jsonb) from public,anon,authenticated;
CREATE OR REPLACE FUNCTION swift_pricing_private.pin_quote(p_pickup jsonb, p_dropoff jsonb, p_zone text)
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
revoke all on function swift_pricing_private.pin_quote(jsonb,jsonb,text) from public,anon,authenticated;
create or replace function public.swift_courier_package_quote(p_pickup jsonb,p_dropoff jsonb,p_zone text,p_package jsonb default null) returns jsonb language plpgsql stable security definer set search_path='' as $$
declare q jsonb;v jsonb;r jsonb;m numeric;
begin
q:=swift_pricing_private.pin_quote(p_pickup,p_dropoff,p_zone);
-- Use the unrounded great-circle distance for the surcharge boundary.
m:=public.srx_geo_miles((p_pickup->>'lat')::float8,(p_pickup->>'lng')::float8,(p_dropoff->>'lat')::float8,(p_dropoff->>'lng')::float8);
v:=swift_pricing_private.package_price(p_package,m,swift_pricing_private.package_config(p_zone));
r:=swift_pricing_private.rates(p_zone,'courier');
if coalesce((r->>'enabled')::boolean,false) then
v:=v||jsonb_build_object('pricing_mode','distance_override','base_cents',(q->>'fee_cents')::int,'long_distance_cents',0,'fee_cents',(q->>'fee_cents')::int);
end if;
return q||v||jsonb_build_object('package',p_package);
end $$;
revoke all on function public.swift_courier_package_quote(jsonb,jsonb,text,jsonb) from public,anon;
grant execute on function public.swift_courier_package_quote(jsonb,jsonb,text,jsonb) to anon,authenticated;
create or replace function public.swift_courier_quote(p_pickup jsonb,p_dropoff jsonb,p_zone text) returns jsonb language sql stable security definer set search_path='' as $$
select public.swift_courier_package_quote(p_pickup,p_dropoff,p_zone,null)
$$;
create or replace function public.swift_admin_courier_packages(p_zone text,p_data jsonb default null) returns jsonb language plpgsql security definer set search_path='' as $$
declare z text:=public.swift_admin_effective_zone(p_zone);k text;c jsonb;
begin
if z is null then raise exception 'Choose one service area';end if;
if p_data is not null then
c:=swift_pricing_private.package_config(z)||p_data;
foreach k in array array['light_cents','standard_cents','heavy_cents','addon_cents'] loop
if jsonb_typeof(c->k) is distinct from 'number' or (c->>k)::numeric<>trunc((c->>k)::numeric) or (c->>k)::numeric not between 0 and 100000 then raise exception 'Use valid whole-cent prices';end if;end loop;
foreach k in array array['threshold_miles','light_kg','standard_kg','max_kg','standard_bags'] loop
if jsonb_typeof(c->k) is distinct from 'number' or (c->>k)::numeric not between .01 and 100 then raise exception 'Use valid positive package limits';end if;end loop;
if (c->>'standard_bags')::numeric<>trunc((c->>'standard_bags')::numeric) or (c->>'light_kg')::numeric>(c->>'standard_kg')::numeric or (c->>'standard_kg')::numeric>(c->>'max_kg')::numeric or (c->>'light_cents')::int>(c->>'standard_cents')::int or (c->>'standard_cents')::int>(c->>'heavy_cents')::int then raise exception 'Use increasing package limits and prices';end if;
insert into swift_pricing_private.courier_packages(zone_id,data,updated_by) values(z,c,auth.uid()) on conflict(zone_id) do update set data=excluded.data,updated_by=excluded.updated_by,updated_at=now();
insert into public.swift_region_audit(actor_id,action,entity,detail) values(auth.uid(),'courier_packages',z,c);
end if;
return swift_pricing_private.package_config(z);
end $$;
revoke all on function public.swift_admin_courier_packages(text,jsonb) from public,anon;
grant execute on function public.swift_admin_courier_packages(text,jsonb) to authenticated;
CREATE OR REPLACE FUNCTION public.swift_courier_request(p_id uuid, p_token uuid, p_request jsonb, p_expected_fee_cents integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare u public.swiftshop_users;r public.customer_order_tracking;q jsonb;snap jsonb;job public.orders;admin_id uuid;old_sub text:=current_setting('request.jwt.claim.sub',true);old_claims text:=current_setting('request.jwt.claims',true);a text;b text;brief text;mode text;payment text;route text;notes text;stops jsonb;
begin
 if auth.uid() is null or not exists(select 1 from auth.users where id=auth.uid() and email_confirmed_at is not null and not coalesce(is_anonymous,false)) then raise exception 'Sign in with a verified customer account' using errcode='42501';end if;
 if p_id is null or p_token is null or p_id=p_token or jsonb_typeof(p_request) is distinct from 'object' or octet_length(p_request::text)>8000 then raise exception 'Invalid courier request';end if;
 perform pg_advisory_xact_lock(hashtext('courier:'||p_id::text));
 select * into r from public.customer_order_tracking where id=p_id;
 if found then
  if r.customer_id is distinct from auth.uid() or r.access_token is distinct from p_token or r.snapshot->'courier_request' is distinct from p_request or r.snapshot->>'courier_service' is distinct from 'true' then raise exception 'Courier request does not match the original' using errcode='42501';end if;
  return public.get_customer_tracking(p_id,p_token);
 end if;
 select * into u from public.swiftshop_users where auth_user_id=auth.uid();if not found then raise exception 'Complete your customer profile';end if;
 mode:=p_request->>'mode';payment:=p_request->>'payment';
 if mode is null or mode not in('send','receive') or payment is null or payment not in('Cash on Delivery','SwiftPay') then raise exception 'Choose Send or Receive and a payment method';end if;
 if length(trim(coalesce(p_request->>'description',''))) not between 2 and 500 or length(trim(coalesce(p_request->>'contact_name',''))) not between 1 and 100 or coalesce(p_request->>'contact_phone','') !~ '^\+?[0-9 ()-]{7,20}$' or length(coalesce(p_request->>'notes',''))>500 or length(coalesce(p_request->>'pickup_label','')) not between 1 and 150 or length(coalesce(p_request->>'dropoff_label','')) not between 1 and 150 then raise exception 'Add package details and the other contact name and phone';end if;
 q:=public.swift_courier_package_quote(p_request->'pickup',p_request->'dropoff',p_request->>'zone_id',p_request->'package');
 if p_expected_fee_cents is distinct from (q->>'fee_cents')::integer then raise exception 'Courier quote changed. Review the price and retry';end if;
 a:=(p_request->'pickup'->>'lat')||','||(p_request->'pickup'->>'lng');b:=(p_request->'dropoff'->>'lat')||','||(p_request->'dropoff'->>'lng');
 route:='https://www.google.com/maps/dir/?api=1&origin='||a||'&destination='||b;
 notes:='COURIER · '||upper(mode)||E'\nPickup: '||(p_request->>'pickup_label')||E'\nDeliver to: '||(p_request->>'dropoff_label')||E'\nOther contact: '||(p_request->>'contact_name')||' · '||(p_request->>'contact_phone')||E'\n'||coalesce(p_request->>'notes','');
 brief:='COURIER · '||upper(mode)||E'\nPackage: '||(p_request->>'description')||E'\n'||notes;
 snap:=jsonb_build_object('customer_name',coalesce(nullif(u.name,''),'Customer'),'phone',coalesce(u.contact_phone,u.phone),'sender_phone',coalesce(u.contact_phone,u.phone),'items','[]'::jsonb,'total',p_expected_fee_cents/100.0,'delivery_fee',p_expected_fee_cents/100.0,'platform_fee',0,'payment',payment,'courier_service',true,'courier_mode',mode,'courier_request',p_request,'courier_pickup',p_request->'pickup','courier_dropoff',p_request->'dropoff','courier_quote',q,'service_zone',q->>'zone_id','pickup_location',a,'customer_location',case when mode='send' then a else b end,'arrival_notes',notes,'routes',jsonb_build_array(route),'dispatch_text',brief);
 perform public.create_customer_tracking(p_id,p_token,snap);
 select id into admin_id from public.profiles where role='admin' and active order by id limit 1;if admin_id is null then raise exception 'Courier dispatch is temporarily unavailable';end if;
 perform set_config('request.jwt.claim.sub',admin_id::text,true);perform set_config('request.jwt.claims',jsonb_build_object('sub',admin_id,'role','authenticated')::text,true);
 update public.customer_order_tracking set phase='finding_runner',dispatch_control='manual',auto_accept_after=null where id=p_id;
 stops:=jsonb_build_array(jsonb_build_object('label',case when mode='send' then 'Pickup · Customer' else 'Pickup · '||(p_request->>'contact_name') end,'location',a),jsonb_build_object('label',case when mode='receive' then 'Deliver · Customer' else 'Deliver · '||(p_request->>'contact_name') end,'location',b));
 job:=public.swift_dispatch_run(p_id,coalesce(nullif(u.name,''),'Customer'),coalesce(u.contact_phone,u.phone),brief,route,case when payment='SwiftPay' then 'SwiftPay' else 'Cash' end,'pickup_dropoff',0,stops,jsonb_build_object('customer_tracking_id',p_id,'customer_location',case when mode='send' then a else b end,'route_notes',notes,'is_paid',false));
 perform set_config('request.jwt.claim.sub',coalesce(old_sub,''),true);perform set_config('request.jwt.claims',coalesce(old_claims,''),true);
 return public.get_customer_tracking(p_id,p_token);
 exception when others then perform set_config('request.jwt.claim.sub',coalesce(old_sub,''),true);perform set_config('request.jwt.claims',coalesce(old_claims,''),true);raise;
end $function$
;
CREATE OR REPLACE FUNCTION public.swiftpay_tracking_invoice()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$

declare line jsonb;item_sum numeric=0;qty integer;price numeric;delivery numeric=3.50;drink_count integer=0;only_brew boolean=true;invoice numeric;tip numeric;

begin

 if tg_op='INSERT' then

  if new.snapshot->>'payment' is distinct from 'SwiftPay' then return new;end if;

  if new.snapshot->>'courier_service'='true' then
   delivery:=(public.swift_courier_package_quote(new.snapshot->'courier_pickup',new.snapshot->'courier_dropoff',new.snapshot->>'service_zone',new.snapshot->'courier_request'->'package')->>'fee_cents')::numeric/100;
   if (new.snapshot->>'total')::numeric is distinct from delivery or jsonb_array_length(new.snapshot->'items')<>0 then raise exception 'Invalid courier total';end if;
   perform public.swiftpay_reserve('delivery',new.id,new.customer_id,round(delivery*100)::bigint,null);
   new.snapshot:=new.snapshot||jsonb_build_object('swiftpay_fee',0.25);return new;
  end if;
  if new.snapshot->>'pickup_service'='true' then

   if new.snapshot->>'store_paid' is distinct from 'true' or jsonb_array_length(new.snapshot->'items')<>0 then raise exception 'SwiftPay pickup covers the service fee for already-paid store items';end if;

   new.snapshot=new.snapshot||jsonb_build_object('total',null,'swiftpay_fee',0.25);

   return new;

  end if;

  if jsonb_array_length(new.snapshot->'items')=0 or coalesce(new.snapshot->>'taco_note','')<>'' then

   new.snapshot=new.snapshot||jsonb_build_object('needs_invoice',true,'total',null,'swiftpay_fee',0.25);return new;

  end if;

  for line in select value from jsonb_array_elements(new.snapshot->'items') loop

   qty=(line->>'quantity')::integer;price=(line->>'price')::numeric;

   if qty is null or qty not between 1 and 100 or price is null or price<0 or price<>round(price,2) then raise exception 'Invalid item quantity or price';end if;

   if not exists(select 1 from public.products catalog where catalog.name=line->>'name' and catalog.category=line->>'category' and public.swift_product_checkout_price(catalog,coalesce(line->'selected_options','{}'::jsonb))=(line->>'price')::numeric) then

    new.snapshot=new.snapshot||jsonb_build_object('needs_invoice',true,'total',null,'swiftpay_fee',0.25);return new;

   end if;

   item_sum=item_sum+qty*price;drink_count=drink_count+qty;

   only_brew=only_brew and lower(trim(coalesce(line->>'category','')))='brew';

  end loop;

  

  tip=coalesce((new.snapshot->>'tip')::numeric,0);

  if tip<0 or tip>1000 or tip<>round(tip,2) then raise exception 'Invalid runner tip';end if;

  delivery:=(public.swift_region_quote(new.snapshot->'items',new.snapshot->>'customer_location')->>'fee_cents')::numeric/100;invoice=item_sum+delivery+tip;

  if (new.snapshot->>'total')::numeric is distinct from invoice then raise exception 'Order total changed. Refresh your checkout';end if;

  perform public.swiftpay_reserve('delivery',new.id,new.customer_id,round(invoice*100)::bigint,null);

  new.snapshot=new.snapshot||jsonb_build_object('swiftpay_fee',0.25);

 elsif new.snapshot is distinct from old.snapshot and exists(select 1 from public.swiftpay_payments where kind='delivery' and reference_id=new.id) then

  if new.snapshot->'total' is distinct from old.snapshot->'total' or new.snapshot->'payment' is distinct from old.snapshot->'payment' or new.snapshot->'items' is distinct from old.snapshot->'items' then raise exception 'A reserved SwiftPay invoice cannot be changed';end if;

 end if;

 if tg_op='UPDATE' then

  if new.phase in ('accepted','preparing','finding_runner') and public.swift_worker_kind() = 'admin' then

   update public.swiftpay_payments set approved_by=auth.uid() where kind='delivery' and reference_id=new.id and state='reserved' and approved_by is null;

  end if;

  if new.phase in ('cancelled','canceled','expired') then update public.swiftpay_payments set state='released',released_at=now() where kind='delivery' and reference_id=new.id and state in ('quoted','reserved');end if;

  if new.linked_order_id is not null and old.linked_order_id is null and new.snapshot->>'payment'='SwiftPay' and not exists(select 1 from public.swiftpay_payments where kind='delivery' and reference_id=new.id and state='reserved') then raise exception 'Wait for the customer to accept the SwiftPay invoice before dispatch';end if;

 end if;

 return new;

end $function$
;
CREATE OR REPLACE FUNCTION swift_tracking_private.runner_location(p_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO ''
AS $function$
declare t public.customer_order_tracking;o public.orders;m swift_tracking_private.motion;points jsonb;fresh boolean;
begin
 select * into t from public.customer_order_tracking where id=p_id;
 if not found or t.phase in('delivered','cancelled') then return jsonb_build_object('active',false);end if;
 select * into o from public.orders where order_id=t.linked_order_id;
 if o.assigned_runner_id is null or o.status not in('Claimed','On the Way') then return jsonb_build_object('active',false);end if;
 select * into m from swift_tracking_private.motion where order_id=p_id and runner_id=o.assigned_runner_id;
 fresh:=coalesce(m.observed_at>now()-interval '30 seconds' and m.observed_at<=now()+interval '10 seconds',false);
 points:=swift_tracking_private.endpoints(p_id);
 return jsonb_build_object('active',true,'fresh',fresh,'lat',case when fresh then m.lat end,'lng',case when fresh then m.lng end,'accuracy',case when fresh then m.accuracy end,'updated_at',m.observed_at,'leg',case when t.snapshot->>'courier_service'='true' then case when coalesce(o.next_stop,0)>0 then 'dropoff' else 'pickup' end when t.phase='on_the_way' or m.departed_at is not null then 'dropoff' else 'pickup' end,'pickup',points->'pickup','dropoff',points->'dropoff','order_id',p_id);
end $function$
;

create or replace function public.swift_admin_courier_tier_review(p_id uuid,p_tier text,p_reason text,p_apply boolean default false) returns jsonb language plpgsql security definer set search_path='' as $$
declare t public.customer_order_tracking;o public.orders;z text;q jsonb;c jsonb;fee integer;review jsonb;
begin
select * into t from public.customer_order_tracking where id=p_id for update;
if not found or t.snapshot->>'courier_service' is distinct from 'true' then raise exception 'Courier booking not found';end if;
z:=public.swift_admin_effective_zone(t.snapshot->>'service_zone');
if z is distinct from t.snapshot->>'service_zone' then raise exception 'Service area access required' using errcode='42501';end if;
if p_tier is null or p_tier not in('light','standard','heavy') or length(trim(coalesce(p_reason,''))) not between 5 and 500 then raise exception 'Choose a tier and record the review reason';end if;
select * into o from public.orders where order_id=t.linked_order_id for update;
q:=t.snapshot->'courier_quote';c:=coalesce(q->'rules',swift_pricing_private.package_config(z));
fee:=(c->>(p_tier||'_cents'))::int+coalesce((q->>'long_distance_cents')::int,0);
review:=jsonb_build_object('tier',p_tier,'reason',trim(p_reason),'reviewed_at',now(),'reviewed_by',auth.uid(),'proposed_fee_cents',fee,'applied',coalesce(p_apply,false));
if p_apply then
if t.phase in('cancelled','delivered') or coalesce(o.next_stop,0)>0 or coalesce(o.is_paid,false) or t.snapshot->>'payment'='SwiftPay' or exists(select 1 from public.swiftpay_payments where kind='delivery' and reference_id=t.id) then raise exception 'This agreed invoice cannot be changed. Record the review only; arrange cancellation and a new customer-approved quote if needed';end if;
if q->>'pricing_mode'='distance_override' then raise exception 'Distance override is active; a package tier does not change that fee';end if;
q:=q||jsonb_build_object('tier',p_tier,'base_cents',(c->>(p_tier||'_cents'))::int,'fee_cents',fee,'authorized_adjustment',true);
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

