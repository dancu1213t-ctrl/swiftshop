select cron.schedule('swiftshop-topup-alerts','* * * * *',$job$
select net.http_post(url:='https://sbjadbqlmkktljfpqowc.supabase.co/functions/v1/topup-alerts',headers:=jsonb_build_object('Content-Type','application/json','x-delivery-worker-secret',(select decrypted_secret from vault.decrypted_secrets where name='delivery_push_worker_secret' limit 1)),body:='{}'::jsonb,timeout_milliseconds:=55000)
where exists(select 1 from public.swiftpay_topups where email_status in('pending','sending','failed') and email_attempts<5 and email_next_at<=now());
$job$);


