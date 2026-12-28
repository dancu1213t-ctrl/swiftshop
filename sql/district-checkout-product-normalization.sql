create function public.swift_checkout_district_items(p_items jsonb) returns jsonb language sql immutable set search_path='' as $$
 select coalesce(jsonb_agg((i-'display_name'-'product_id'-'offer_pickup')||jsonb_build_object('selected_options',coalesce(i->'selected_options','{}'::jsonb)) order by ord),'[]'::jsonb) from jsonb_array_elements(p_items) with ordinality as t(i,ord)
$$;
revoke all on function public.swift_checkout_district_items(jsonb) from public,anon,authenticated;

CREATE OR REPLACE FUNCTION public.swift_checkout_district_check(p_snapshot jsonb, p_device jsonb DEFAULT NULL::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare q jsonb;ticket uuid;u uuid:=auth.uid();sender_contact text;
begin
 if u is null then raise exception 'Sign in before checking your delivery district.' using errcode='42501';end if;
 if jsonb_typeof(p_snapshot) is distinct from 'object' or octet_length(p_snapshot::text)>40000 then raise exception 'Invalid checkout.';end if;
 select coalesce(s.contact_phone,s.phone) into sender_contact from public.swiftshop_users s where s.auth_user_id=u;
 if not found then raise exception 'Complete your customer profile before ordering.';end if;
 q:=public.swift_checkout_district_rules(p_snapshot,p_device,sender_contact);
 delete from public.swift_checkout_district_checks where expires_at<now();
 insert into public.swift_checkout_district_checks(customer_id,destination,items,recipient,zone_id,device_district)
 values(u,p_snapshot->>'customer_location',public.swift_checkout_district_items(p_snapshot->'items'),coalesce(p_snapshot->'gift','null'::jsonb),q->>'zone_id',q->>'device_district') returning id into ticket;
 return jsonb_build_object('token',ticket,'zone_id',q->>'zone_id','expires_in',300);
end $function$
;

CREATE OR REPLACE FUNCTION public.swift_checkout_district_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare proof public.swift_checkout_district_checks;ticket uuid;
begin
 if tg_op='UPDATE' then
  if new.snapshot->>'customer_location' is distinct from old.snapshot->>'customer_location' or public.swift_checkout_district_items(new.snapshot->'items') is distinct from public.swift_checkout_district_items(old.snapshot->'items') or new.snapshot->'gift' is distinct from old.snapshot->'gift' then raise exception 'The cart and delivery recipient cannot change after checkout. Cancel and reorder.';end if;
  return new;
 end if;
 if new.snapshot->>'courier_service'='true' or new.snapshot->>'pickup_service'='true' or jsonb_array_length(coalesce(new.snapshot->'items','[]'::jsonb))=0 then return new;end if;
 begin ticket:=(new.snapshot->>'district_check_token')::uuid;exception when others then ticket:=null;end;
 select * into proof from public.swift_checkout_district_checks where id=ticket for update;
 if not found or proof.customer_id is distinct from auth.uid() or proof.customer_id is distinct from new.customer_id or proof.expires_at<now()
  or (proof.order_id is not null and proof.order_id<>new.id) or proof.destination is distinct from new.snapshot->>'customer_location'
  or proof.items is distinct from public.swift_checkout_district_items(new.snapshot->'items') or proof.recipient is distinct from coalesce(new.snapshot->'gift','null'::jsonb)
  or proof.zone_id is distinct from new.zone_id then
  raise exception 'Delivery district verification is missing or changed. Update SwiftShop, reopen checkout and check your location again.';
 end if;
 update public.swift_checkout_district_checks set order_id=new.id where id=ticket;
 return new;
end $function$
;

