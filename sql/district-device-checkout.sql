-- Short-lived checkout proofs bind the recipient, cart and destination to a server district check.
create table public.swift_checkout_district_checks (
 id uuid primary key default gen_random_uuid(), customer_id uuid not null references auth.users(id) on delete cascade,
 destination text not null, items jsonb not null, recipient jsonb not null,
 zone_id text not null, device_district text, expires_at timestamptz not null default now()+interval '5 minutes',
 order_id uuid unique
);
alter table public.swift_checkout_district_checks enable row level security;
revoke all on public.swift_checkout_district_checks from public,anon,authenticated;
create index on public.swift_checkout_district_checks(expires_at);

create function public.swift_checkout_district_rules(p_snapshot jsonb,p_device jsonb,p_sender_phone text)
returns jsonb language plpgsql security definer set search_path='' as $$
declare point text:=p_snapshot->>'customer_location'; parts text[]; lat float8;lng float8;q jsonb; d text;g jsonb:=coalesce(p_snapshot->'gift','null'::jsonb);stamp timestamptz;acc numeric;
begin
 if coalesce(point,'') !~ '^[[:space:]]*-?[0-9]+([.][0-9]+)?[[:space:]]*,[[:space:]]*-?[0-9]+([.][0-9]+)?[[:space:]]*$' then raise exception 'Confirm an exact delivery pin before ordering.';end if;
 parts:=string_to_array(point,',');lat:=parts[1]::float8;lng:=parts[2]::float8;
 if abs(lat)>90 or abs(lng)>180 then raise exception 'Invalid delivery pin.';end if;
 q:=public.swift_region_quote(p_snapshot->'items',point);
 if public.swift_district_at(lat,lng) is distinct from q->>'district_id' then raise exception 'Delivery must stay inside the store district, including orders for someone else.';end if;
 if g<>'null'::jsonb then
  if jsonb_typeof(g) is distinct from 'object' or length(trim(coalesce(g->>'name','')))<1 or length(coalesce(g->>'address',''))<8
   or length(regexp_replace(coalesce(g->>'phone',''),'[^0-9]','','g')) not between 7 and 15
   or public.swift_customer_phone_key(g->>'phone')=public.swift_customer_phone_key(p_sender_phone)
   or g->>'coordinates' is distinct from point
   or p_snapshot->>'customer_name' is distinct from g->>'name'
   or public.swift_customer_phone_key(p_snapshot->>'phone') is distinct from public.swift_customer_phone_key(g->>'phone')
   or coalesce(p_snapshot->>'payment','') in ('Cash','Cash on Delivery','') then
   raise exception 'For someone else, provide a different recipient name and phone, their exact local pin, and a sender-paid payment method.';
  end if;
 else
  if jsonb_typeof(p_device) is distinct from 'object' then raise exception 'Check your device location to order for yourself. Update SwiftShop if this check is missing.';end if;
  begin lat:=(p_device->>'latitude')::float8;lng:=(p_device->>'longitude')::float8;acc:=(p_device->>'accuracy')::numeric;stamp:=(p_device->>'recorded_at')::timestamptz;
  exception when others then raise exception 'A fresh, accurate device location is required.';end;
  if lat is null or lng is null or abs(lat)>90 or abs(lng)>180 or lat::text='NaN' or lng::text='NaN' or acc is null or acc::text='NaN' or acc<=0 or acc>250 or stamp is null or stamp<now()-interval '90 seconds' or stamp>now()+interval '15 seconds' then raise exception 'A fresh, accurate device location is required. Enable precise location and try again.';end if;
  d:=public.swift_district_at(lat,lng);
  if d is distinct from q->>'district_id' then raise exception 'You are outside this store district. Choose a local store, or select Ordering for someone else and pin their local address.';end if;
 end if;
 return q||jsonb_build_object('device_district',d);
end $$;
revoke all on function public.swift_checkout_district_rules(jsonb,jsonb,text) from public,anon,authenticated;

create function public.swift_checkout_district_check(p_snapshot jsonb,p_device jsonb default null)
returns jsonb language plpgsql security definer set search_path='' as $$
declare q jsonb;ticket uuid;u uuid:=auth.uid();sender_contact text;
begin
 if u is null then raise exception 'Sign in before checking your delivery district.' using errcode='42501';end if;
 if jsonb_typeof(p_snapshot) is distinct from 'object' or octet_length(p_snapshot::text)>40000 then raise exception 'Invalid checkout.';end if;
 select coalesce(s.contact_phone,s.phone) into sender_contact from public.swiftshop_users s where s.auth_user_id=u;
 if not found then raise exception 'Complete your customer profile before ordering.';end if;
 q:=public.swift_checkout_district_rules(p_snapshot,p_device,sender_contact);
 delete from public.swift_checkout_district_checks where expires_at<now();
 insert into public.swift_checkout_district_checks(customer_id,destination,items,recipient,zone_id,device_district)
 values(u,p_snapshot->>'customer_location',p_snapshot->'items',coalesce(p_snapshot->'gift','null'::jsonb),q->>'zone_id',q->>'device_district') returning id into ticket;
 return jsonb_build_object('token',ticket,'zone_id',q->>'zone_id','expires_in',300);
end $$;
revoke all on function public.swift_checkout_district_check(jsonb,jsonb) from public,anon;
grant execute on function public.swift_checkout_district_check(jsonb,jsonb) to authenticated;

create function public.swift_checkout_district_guard() returns trigger language plpgsql security definer set search_path='' as $$
declare proof public.swift_checkout_district_checks;ticket uuid;
begin
 if tg_op='UPDATE' then
  if new.snapshot->>'customer_location' is distinct from old.snapshot->>'customer_location' or new.snapshot->'items' is distinct from old.snapshot->'items' or new.snapshot->'gift' is distinct from old.snapshot->'gift' then raise exception 'The cart and delivery recipient cannot change after checkout. Cancel and reorder.';end if;
  return new;
 end if;
 if new.snapshot->>'courier_service'='true' or new.snapshot->>'pickup_service'='true' or jsonb_array_length(coalesce(new.snapshot->'items','[]'::jsonb))=0 then return new;end if;
 begin ticket:=(new.snapshot->>'district_check_token')::uuid;exception when others then ticket:=null;end;
 select * into proof from public.swift_checkout_district_checks where id=ticket for update;
 if not found or proof.customer_id is distinct from auth.uid() or proof.customer_id is distinct from new.customer_id or proof.expires_at<now()
  or (proof.order_id is not null and proof.order_id<>new.id) or proof.destination is distinct from new.snapshot->>'customer_location'
  or proof.items is distinct from new.snapshot->'items' or proof.recipient is distinct from coalesce(new.snapshot->'gift','null'::jsonb)
  or proof.zone_id is distinct from new.zone_id then
  raise exception 'Delivery district verification is missing or changed. Update SwiftShop, reopen checkout and check your location again.';
 end if;
 update public.swift_checkout_district_checks set order_id=new.id where id=ticket;
 return new;
end $$;
revoke all on function public.swift_checkout_district_guard() from public,anon,authenticated;
create trigger z00_checkout_district_guard before insert or update of snapshot on public.customer_order_tracking for each row execute function public.swift_checkout_district_guard();
