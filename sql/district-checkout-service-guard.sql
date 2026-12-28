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
 if jsonb_array_length(coalesce(new.snapshot->'items','[]'::jsonb))=0 then return new;end if;
 if new.snapshot->>'courier_service'='true' or new.snapshot->>'pickup_service'='true' then raise exception 'Store items must use store checkout, not a courier or pickup booking.';end if;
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

