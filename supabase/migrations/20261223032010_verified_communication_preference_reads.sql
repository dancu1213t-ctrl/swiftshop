begin;
alter policy "customer reads own communication choices" on public.swift_customer_communication_preferences
using(customer_id=(select auth.uid()) and coalesce((select (auth.jwt()->>'is_anonymous')::boolean),false)=false);
commit;