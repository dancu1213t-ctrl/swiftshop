create or replace function public.swiftpay_topup_submit(p_id uuid,p_name text,p_district text,p_amount_cents bigint,p_bank_reference text,p_receipt_path text) returns jsonb language plpgsql security definer set search_path='' as $$
declare u public.swiftshop_users;t public.swiftpay_topups;
begin
 if auth.uid() is null or not exists(select 1 from auth.users where id=auth.uid() and email_confirmed_at is not null) then raise exception 'Sign in to request a top-up' using errcode='42501';end if;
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


