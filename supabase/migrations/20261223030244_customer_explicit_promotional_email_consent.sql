begin;
create table public.swift_customer_communication_preferences(
 customer_id uuid primary key references auth.users(id) on delete cascade,
 email text not null,
 marketing_email boolean not null default false,
 consent_version integer not null default 1 check(consent_version=1),
 consented_at timestamptz,revoked_at timestamptz,setup_seen_at timestamptz,
 updated_at timestamptz not null default now()
);
alter table public.swift_customer_communication_preferences enable row level security;
revoke all on public.swift_customer_communication_preferences from public,anon,authenticated;
grant select on public.swift_customer_communication_preferences to authenticated;
create policy "customer reads own communication choices" on public.swift_customer_communication_preferences for select to authenticated using(customer_id=(select auth.uid()));

create function public.swift_customer_communication_preferences(p_marketing_email boolean default null,p_setup_seen boolean default false) returns jsonb
language plpgsql security definer set search_path='' as $$
declare uid uuid:=auth.uid();address text;r public.swift_customer_communication_preferences;chosen boolean;
begin
 select lower(trim(email)) into address from auth.users where id=uid and email_confirmed_at is not null and deleted_at is null and not coalesce(is_anonymous,false) and (banned_until is null or banned_until<now());
 if address is null then raise exception 'Verified customer session required' using errcode='42501';end if;
 perform pg_advisory_xact_lock(hashtext('communication-preferences:'||uid::text));
 select * into r from public.swift_customer_communication_preferences where customer_id=uid for update;
 if p_marketing_email is not null or p_setup_seen then
  chosen:=coalesce(p_marketing_email,r.marketing_email and r.email=address,false);
  insert into public.swift_customer_communication_preferences(customer_id,email,marketing_email,consented_at,revoked_at,setup_seen_at)
  values(uid,address,chosen,case when chosen then coalesce(case when r.marketing_email and r.email=address then r.consented_at end,now()) end,case when not chosen then now() end,case when p_setup_seen then coalesce(r.setup_seen_at,now()) else r.setup_seen_at end)
  on conflict(customer_id) do update set email=excluded.email,marketing_email=excluded.marketing_email,consented_at=excluded.consented_at,revoked_at=excluded.revoked_at,setup_seen_at=excluded.setup_seen_at,updated_at=now()
  returning * into r;
  -- A new explicit opt-in may re-subscribe; merely viewing/closing setup may not.
  if p_marketing_email is not null then
   insert into public.swift_email_suppressions(email,unsubscribed_at) values(address,case when p_marketing_email then null else now() end)
   on conflict(email) do update set unsubscribed_at=excluded.unsubscribed_at;
  end if;
 end if;
 return jsonb_build_object('marketing_email',coalesce(r.marketing_email and r.email=address,false) and not exists(select 1 from public.swift_email_suppressions where email=address and unsubscribed_at is not null),'setup_seen',r.setup_seen_at is not null,'email',address);
end $$;
revoke all on function public.swift_customer_communication_preferences(boolean,boolean) from public,anon;
grant execute on function public.swift_customer_communication_preferences(boolean,boolean) to authenticated;

-- Enforce the choice both when constructing the audience and immediately
-- before an email worker claims a queued job. No existing users are opted in.
do $$
declare d text;patched text;needle text:='u.email_confirmed_at is not null';guard text;
begin
 select pg_get_functiondef('public.swift_email_admin(text,uuid,text,text)'::regprocedure) into d;
 if (length(d)-length(replace(d,needle,'')))/length(needle)<>3 then raise exception 'Unexpected email audience definition; review before applying';end if;
 guard:=needle||' and exists(select 1 from public.swift_customer_communication_preferences pref where pref.customer_id=u.id and pref.email=lower(trim(u.email)) and pref.marketing_email)';
 patched:=replace(d,needle,guard);execute patched;
 select pg_get_functiondef('public.swift_email_claim()'::regprocedure) into d;
 needle:='update public.swift_email_deliveries set status=''skipped'',last_error=''Unsubscribed''';
 if strpos(d,needle)=0 then raise exception 'Unexpected email claim definition; review before applying';end if;
 patched:=replace(d,needle,'update public.swift_email_deliveries delivery set status=''skipped'',last_error=''Promotional email consent not active'' where delivery.status in(''pending'',''failed'',''sending'') and not exists(select 1 from public.swift_customer_communication_preferences pref join auth.users u on u.id=pref.customer_id where pref.email=delivery.email and pref.marketing_email and lower(trim(u.email))=pref.email and u.email_confirmed_at is not null and u.deleted_at is null and not coalesce(u.is_anonymous,false) and (u.banned_until is null or u.banned_until<now())); '||needle);
 execute patched;
end $$;
notify pgrst,'reload schema';
commit;
