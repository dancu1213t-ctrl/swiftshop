begin;
drop trigger zz_order_receipt on public.customer_order_tracking;
create or replace function public.swift_enqueue_order_receipt() returns trigger language plpgsql security definer set search_path='' as $$
declare email_address text; payment_state text;
begin
 if new.phase is distinct from 'delivered' or old.phase is not distinct from 'delivered' then return new;end if;
 select lower(trim(email)) into email_address from auth.users where id=new.customer_id and email_confirmed_at is not null and deleted_at is null and not coalesce(is_anonymous,false) and (banned_until is null or banned_until<now());
 select state into payment_state from public.swiftpay_payments where kind='delivery' and reference_id=new.id;
 insert into public.swift_order_receipts(tracking_id,recipient,payload,status,last_error)
 values(new.id,email_address,jsonb_build_object(
 'event','completed','order_id',new.id,'created_at',new.created_at,'completed_at',new.updated_at,'reference',new.snapshot->>'original_order_number',
 'items',new.snapshot->'items','total',new.snapshot->'total','delivery_fee',new.snapshot->'delivery_fee',
 'platform_fee',new.snapshot->'platform_fee','tip',new.snapshot->'tip','swiftpay_fee',new.snapshot->'swiftpay_fee',
 'payment',new.snapshot->>'payment','payment_state',coalesce(payment_state,'pending'),
 'courier_service',new.snapshot->'courier_service','pickup_service',new.snapshot->'pickup_service',
 'needs_invoice',new.snapshot->'needs_invoice','taco_note',case when coalesce(new.snapshot->>'taco_note','')<>'' then true else false end),
 case when email_address is null then 'skipped' else 'pending' end,
 case when email_address is null then 'No verified account email' else null end) on conflict(tracking_id) do nothing;
 return new;
end $$;
create trigger zz_order_receipt after update of phase on public.customer_order_tracking for each row when (new.phase='delivered' and old.phase is distinct from 'delivered') execute function public.swift_enqueue_order_receipt();
update public.swift_order_receipts set status='skipped',last_error='Placement emails disabled; email is sent only on completion.' where status in('pending','failed','sending');
commit;