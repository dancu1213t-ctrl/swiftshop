begin;
create table public.swiftpay_topups(
 id uuid primary key, customer_id uuid not null references auth.users(id) on delete cascade,
 profile_id uuid not null references public.swiftshop_users(id) on delete cascade,name text not null check(length(name) between 1 and 100),
 district text not null check(district in('Belize','Cayo','Corozal','Orange Walk','Stann Creek','Toledo')),
 amount_cents bigint not null check(amount_cents between 100 and 10000000),bank_reference text not null check(length(bank_reference) between 3 and 100),
 receipt_path text not null unique,status text not null default 'pending' check(status in('pending','approved','rejected')),
 created_at timestamptz not null default now(),reviewed_at timestamptz,reviewed_by uuid references auth.users(id),note text not null default '',
 email_status text not null default 'pending' check(email_status in('pending','sending','sent','failed','review')),
 email_attempts integer not null default 0,email_next_at timestamptz not null default now(),email_first_at timestamptz,email_lease uuid,email_message jsonb,email_error text,email_provider_id text
);
create index swiftpay_topups_pending on public.swiftpay_topups(status,created_at desc);
create index swiftpay_topups_customer on public.swiftpay_topups(customer_id,created_at desc);
alter table public.swiftpay_topups enable row level security;
revoke all on public.swiftpay_topups from anon,authenticated;
grant select on public.swiftpay_topups to authenticated;
grant all on public.swiftpay_topups to service_role;
create function public.swift_topup_admin() returns boolean language plpgsql stable security definer set search_path='' as $$
begin if auth.uid() is null then return false;end if;return public.swift_admin_session();exception when others then return false;end $$;
revoke all on function public.swift_topup_admin() from public,anon;grant execute on function public.swift_topup_admin() to authenticated;
create policy topup_read on public.swiftpay_topups for select to authenticated using(customer_id=(select auth.uid()) or (select public.swift_topup_admin()));
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types) values('swiftpay-receipts','swiftpay-receipts',false,5242880,array['image/jpeg','image/png','image/webp']) on conflict(id) do nothing;
create policy topup_receipt_insert on storage.objects for insert to authenticated with check(bucket_id='swiftpay-receipts' and (storage.foldername(name))[1]=(select auth.uid())::text and name ~ '^[0-9a-f-]{36}/[0-9a-f-]{36}/receipt[.](jpg|png|webp)$');
create policy topup_receipt_read on storage.objects for select to authenticated using(bucket_id='swiftpay-receipts' and ((storage.foldername(name))[1]=(select auth.uid())::text or (select public.swift_topup_admin())));
create policy topup_receipt_orphan_delete on storage.objects for delete to authenticated using(bucket_id='swiftpay-receipts' and (storage.foldername(name))[1]=(select auth.uid())::text and not exists(select 1 from public.swiftpay_topups t where t.receipt_path=storage.objects.name));
create function public.swiftpay_topup_submit(p_id uuid,p_name text,p_district text,p_amount_cents bigint,p_bank_reference text,p_receipt_path text) returns jsonb language plpgsql security definer set search_path='' as $$
declare u public.swiftshop_users;t public.swiftpay_topups;
begin
 if auth.uid() is null then raise exception 'Sign in to request a top-up' using errcode='42501';end if;
 select * into u from public.swiftshop_users where auth_user_id=auth.uid() for update;
 if not found then raise exception 'Finish your SwiftShop profile first';end if;
 select * into t from public.swiftpay_topups where id=p_id;
 if found then
 if t.customer_id<>auth.uid() or t.amount_cents<>p_amount_cents or t.receipt_path<>p_receipt_path or t.bank_reference<>trim(p_bank_reference) then raise exception 'Request reference already used';end if;
 return jsonb_build_object('id',t.id,'status',t.status);end if;
 if p_id is null or p_amount_cents is null or p_amount_cents not between 100 and 10000000 or length(trim(coalesce(p_name,''))) not between 1 and 100 or length(trim(coalesce(p_bank_reference,''))) not between 3 and 100 or p_district is null or p_district not in('Belize','Cayo','Corozal','Orange Walk','Stann Creek','Toledo') then raise exception 'Enter your name, district, amount and bank transfer reference';end if;
 if p_receipt_path is null or p_receipt_path !~ ('^'||auth.uid()::text||'/'||p_id::text||'/receipt[.](jpg|png|webp)$') or not exists(select 1 from storage.objects where bucket_id='swiftpay-receipts' and name=p_receipt_path) then raise exception 'Upload your bank transfer screenshot first';end if;
 if (select count(*) from public.swiftpay_topups where customer_id=auth.uid() and status='pending')>=3 or (select count(*) from public.swiftpay_topups where customer_id=auth.uid() and created_at>now()-interval '24 hours')>=5 then raise exception 'You already have top-up requests awaiting review. Please contact support';end if;
 if exists(select 1 from public.swiftpay_topups where profile_id=u.id and lower(bank_reference)=lower(trim(p_bank_reference))) then raise exception 'This bank transfer reference has already been submitted';end if;
 insert into public.swiftpay_topups(id,customer_id,profile_id,name,district,amount_cents,bank_reference,receipt_path) values(p_id,auth.uid(),u.id,trim(p_name),p_district,p_amount_cents,trim(p_bank_reference),p_receipt_path) returning * into t;
 return jsonb_build_object('id',t.id,'status',t.status);
end $$;
create function public.swiftpay_topup_review(p_id uuid,p_approve boolean,p_note text default '') returns jsonb language plpgsql security definer set search_path='' as $$
declare t public.swiftpay_topups;u public.swiftshop_users;result jsonb;
begin
 perform public.swift_admin_session();
 if p_approve is null or length(coalesce(p_note,''))>500 then raise exception 'Invalid review';end if;
 select * into t from public.swiftpay_topups where id=p_id for update;if not found then raise exception 'Top-up request not found';end if;
 if t.status<>'pending' then return jsonb_build_object('id',t.id,'status',t.status,'alreadyReviewed',true);end if;
 if p_approve then
 select * into u from public.swiftshop_users where id=t.profile_id for update;
 if not found or u.auth_user_id is distinct from t.customer_id then raise exception 'The customer account has changed. Contact support';end if;
 result=public.swiftpay_admin_adjust(u.id,round(coalesce(u.balance,0)*100)::bigint+t.amount_cents,'Bank top-up '||t.id::text||' / '||t.bank_reference,t.id,round(coalesce(u.balance,0)*100)::bigint);
 end if;
 update public.swiftpay_topups set status=case when p_approve then 'approved' else 'rejected' end,reviewed_by=auth.uid(),reviewed_at=now(),note=coalesce(p_note,'') where id=t.id;
 return jsonb_build_object('id',t.id,'status',case when p_approve then 'approved' else 'rejected' end,'credit',result);
end $$;
revoke all on function public.swiftpay_topup_submit(uuid,text,text,bigint,text,text),public.swiftpay_topup_review(uuid,boolean,text) from public,anon;
grant execute on function public.swiftpay_topup_submit(uuid,text,text,bigint,text,text),public.swiftpay_topup_review(uuid,boolean,text) to authenticated;
create function public.swiftpay_topup_email_claim() returns jsonb language plpgsql security definer set search_path='' as $$
declare t public.swiftpay_topups;
begin
 update public.swiftpay_topups set email_status='review',email_error='Retry window elapsed' where email_status in('sending','failed') and email_first_at<now()-interval '23 hours';
 select * into t from public.swiftpay_topups where email_status in('pending','failed','sending') and email_attempts<5 and email_next_at<=now() order by created_at for update skip locked limit 1;
 if not found then return null;end if;
 update public.swiftpay_topups set email_status='sending',email_attempts=email_attempts+1,email_first_at=coalesce(email_first_at,now()),email_next_at=now()+interval '5 minutes',email_lease=gen_random_uuid() where id=t.id returning * into t;
 return to_jsonb(t);
end $$;
revoke all on function public.swiftpay_topup_email_claim() from public,anon,authenticated;grant execute on function public.swiftpay_topup_email_claim() to service_role;
create table public.swift_store_favourites(customer_id uuid not null references auth.users(id) on delete cascade,category text not null check(length(category) between 1 and 120),created_at timestamptz not null default now(),primary key(customer_id,category));
alter table public.swift_store_favourites enable row level security;
revoke all on public.swift_store_favourites from anon,authenticated;grant select,insert,delete on public.swift_store_favourites to authenticated;
create policy store_favourites_own on public.swift_store_favourites for all to authenticated using(customer_id=(select auth.uid())) with check(customer_id=(select auth.uid()));
notify pgrst,'reload schema';
commit;
