-- Server-only queue leasing. Browser clients register devices through separate RPCs.
begin;
revoke execute on function public.claim_delivery_push_jobs(), public.claim_delivery_push_jobs_v2(), public.claim_promotion_push_jobs() from public, anon, authenticated;
grant execute on function public.claim_delivery_push_jobs(), public.claim_delivery_push_jobs_v2(), public.claim_promotion_push_jobs() to service_role;
commit;
