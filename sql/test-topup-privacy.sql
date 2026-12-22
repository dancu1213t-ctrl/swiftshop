begin;
create temp table topup_qa_context as select s.auth_user_id uid,s.id profile,gen_random_uuid() request,gen_random_uuid() other from public.swiftshop_users s join auth.users a on a.id=s.auth_user_id where a.email_confirmed_at is not null and not exists(select 1 from public.swift_admin_portal_members m where m.user_id=a.id and m.active) limit 1;
grant select on topup_qa_context to authenticated;
insert into public.swiftpay_topups(id,customer_id,profile_id,name,district,amount_cents,bank_reference,receipt_path) select request,uid,profile,'Private QA','Cayo',100,'QA-'||request,uid::text||'/'||request||'/receipt.png' from topup_qa_context;
insert into storage.objects(bucket_id,name,owner_id,metadata) select 'swiftpay-receipts',uid::text||'/'||request||'/receipt.png',uid::text,'{"mimetype":"image/png","size":1}' from topup_qa_context;
set local role authenticated;
select set_config('request.jwt.claim.sub',(select uid::text from topup_qa_context),true),set_config('request.jwt.claims',(select jsonb_build_object('sub',uid,'role','authenticated','is_anonymous',false)::text from topup_qa_context),true);
do $$begin
 if (select count(*) from public.swiftpay_topups where id=(select request from topup_qa_context))<>1 then raise exception 'Own request invisible';end if;
 if (select count(*) from storage.objects where bucket_id='swiftpay-receipts' and name=(select uid::text||'/'||request||'/receipt.png' from topup_qa_context))<>1 then raise exception 'Own receipt invisible';end if;
 insert into public.swift_store_favourites(customer_id,category) select uid,'QA-'||request from topup_qa_context;
 if (select count(*) from public.swift_store_favourites where category=(select 'QA-'||request from topup_qa_context))<>1 then raise exception 'Own favourite missing';end if;
end $$;
select set_config('request.jwt.claim.sub',(select other::text from topup_qa_context),true),set_config('request.jwt.claims',(select jsonb_build_object('sub',other,'role','authenticated','is_anonymous',false)::text from topup_qa_context),true);
do $$begin
 if exists(select 1 from public.swiftpay_topups where id=(select request from topup_qa_context)) then raise exception 'Other customer can read request';end if;
 if exists(select 1 from public.swift_store_favourites where category=(select 'QA-'||request from topup_qa_context)) then raise exception 'Other customer can read favourites';end if;
 if exists(select 1 from storage.objects where bucket_id='swiftpay-receipts' and name=(select uid::text||'/'||request||'/receipt.png' from topup_qa_context)) then raise exception 'Other customer can read receipt';end if;
end $$;
reset role;
rollback;
select 'PASS RLS: own favourites, request and receipt readable; another customer cannot read them; all test rows rolled back' result;
