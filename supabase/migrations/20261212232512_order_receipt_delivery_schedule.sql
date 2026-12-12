select cron.schedule('swiftshop-order-receipts','* * * * *',$job$
select net.http_post(
 url:='https://sbjadbqlmkktljfpqowc.supabase.co/functions/v1/order-receipts',
 headers:=jsonb_build_object('Content-Type','application/json','x-delivery-worker-secret',(select decrypted_secret from vault.decrypted_secrets where name='delivery_push_worker_secret' limit 1)),
 body:='{}'::jsonb,timeout_milliseconds:=55000
) where exists(select 1 from public.swift_order_receipts where status in('pending','failed','sending') and attempts<5 and next_attempt_at<=now());
$job$);