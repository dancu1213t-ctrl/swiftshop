begin;
create table public.swift_order_receipts (
 id uuid primary key default gen_random_uuid(),
 tracking_id uuid not null unique references public.customer_order_tracking(id) on delete cascade,
 recipient text,
 payload jsonb not null,
 message jsonb,
 status text not null default 'pending' check(status in('pending','sending','sent','failed','review','skipped')),
 attempts integer not null default 0 check(attempts>=0),
 first_attempt_at timestamptz,
 next_attempt_at timestamptz not null default now(),
 lease_id uuid,
 provider_id text,
 last_error text,
 created_at timestamptz not null default now(),
 sent_at timestamptz
);
alter table public.swift_order_receipts enable row level security;
revoke all on public.swift_order_receipts from public,anon,authenticated;
grant all on public.swift_order_receipts to service_role;
create index swift_order_receipts_pending on public.swift_order_receipts(next_attempt_at) where status in('pending','failed','sending');
create function public.swift_enqueue_order_receipt() returns trigger language plpgsql security definer set search_path='' as $$
declare email_address text; payment_state text;
begin
 select lower(trim(email)) into email_address from auth.users where id=new.customer_id and email_confirmed_at is not null and deleted_at is null and not coalesce(is_anonymous,false) and (banned_until is null or banned_until<now());
 select state into payment_state from public.swiftpay_payments where kind='delivery' and reference_id=new.id;
 insert into public.swift_order_receipts(tracking_id,recipient,payload,status,last_error)
 values(new.id,email_address,jsonb_build_object(
 'order_id',new.id,'created_at',new.created_at,'reference',new.snapshot->>'original_order_number',
 'items',new.snapshot->'items','total',new.snapshot->'total','delivery_fee',new.snapshot->'delivery_fee',
 'platform_fee',new.snapshot->'platform_fee','tip',new.snapshot->'tip','swiftpay_fee',new.snapshot->'swiftpay_fee',
 'payment',new.snapshot->>'payment','payment_state',coalesce(payment_state,'pending'),
 'courier_service',new.snapshot->'courier_service','pickup_service',new.snapshot->'pickup_service',
 'needs_invoice',new.snapshot->'needs_invoice','taco_note',case when coalesce(new.snapshot->>'taco_note','')<>'' then true else false end),
 case when email_address is null then 'skipped' else 'pending' end,
 case when email_address is null then 'No verified account email' else null end) on conflict(tracking_id) do nothing;
 return new;
end $$;
revoke all on function public.swift_enqueue_order_receipt() from public,anon,authenticated;
create trigger zz_order_receipt after insert on public.customer_order_tracking for each row execute function public.swift_enqueue_order_receipt();
create function public.swift_order_receipt_claim() returns jsonb language plpgsql security definer set search_path='' as $$
declare job public.swift_order_receipts;
begin
 update public.swift_order_receipts set status='review',last_error='Automatic retry window elapsed; inspect provider before retrying.' where status in('sending','failed') and first_attempt_at<now()-interval '23 hours';
 select * into job from public.swift_order_receipts where
 ((status in('pending','failed') and attempts<5 and next_attempt_at<=now()) or
 (status='sending' and attempts<5 and next_attempt_at<=now()))
 order by next_attempt_at for update skip locked limit 1;
 if not found then return null;end if;
 update public.swift_order_receipts set status='sending',attempts=attempts+1,first_attempt_at=coalesce(first_attempt_at,now()),next_attempt_at=now()+interval '5 minutes',lease_id=gen_random_uuid() where id=job.id returning * into job;
 return to_jsonb(job);
end $$;
revoke all on function public.swift_order_receipt_claim() from public,anon,authenticated;
grant execute on function public.swift_order_receipt_claim() to service_role;
create function public.swift_order_receipt_health() returns jsonb language plpgsql security definer set search_path='' as $$
begin
 if auth.uid() is null or public.swift_worker_kind() is distinct from 'admin' then raise exception 'Administrator required' using errcode='42501';end if;
 return jsonb_build_object('counts',(select coalesce(jsonb_object_agg(status,n),'{}') from(select status,count(*) n from public.swift_order_receipts group by status)x),'recent',(select coalesce(jsonb_agg(x),'[]') from(select tracking_id,status,attempts,last_error,created_at,sent_at from public.swift_order_receipts order by created_at desc limit 20)x));
end $$;
revoke all on function public.swift_order_receipt_health() from public,anon;
grant execute on function public.swift_order_receipt_health() to authenticated;
notify pgrst,'reload schema';
commit;
