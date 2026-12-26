begin;
-- These APIs deliberately cross RLS only after the existing verified portal/area checks.
create or replace function public.swift_admin_store_editor(p_category text,p_data jsonb default null) returns jsonb language plpgsql security definer set search_path='' as $$
declare r public.swift_store_registry; a jsonb; k text; z text; lat float8; lng float8; h jsonb; v text;
begin
 perform public.swift_admin_check_store(p_category);a:=public.swift_admin_portal_access();
 select * into r from public.swift_store_registry where category=p_category for update;
 if not found then raise exception 'Store not found';end if;
 if p_data is not null then
  if jsonb_typeof(p_data)<>'object' or octet_length(p_data::text)>1800000 then raise exception 'Store details are too large';end if;
  for k in select jsonb_object_keys(p_data) loop
   if k<>all(array['version','name','business_type','zone_id','phone','address','description','latitude','longitude','logo','cover_image','tags','opens_at','closes_at','auto_close','weekly_hours','is_open','status']) then raise exception 'Unsupported store field: %',k;end if;
  end loop;
  if p_data ? 'version' and (p_data->>'version')::timestamptz is distinct from r.updated_at then raise exception 'This store changed. Close and reopen its editor before saving.' using errcode='40001';end if;
  z:=coalesce(p_data->>'zone_id',r.zone_id);
  if z is distinct from r.zone_id then
   if a->>'role'<>'owner' then raise exception 'Only the owner can move a store to another service area' using errcode='42501';end if;
   if not exists(select 1 from public.swift_service_zones where id=z) then raise exception 'Choose a service area';end if;
   if exists(select 1 from public.swift_merchant_order_parts where category=p_category and completed_at is null and decision not in('rejected','cancelled')) then raise exception 'Finish outstanding store orders before changing its service area';end if;
  end if;
  if p_data ? 'name' and (length(trim(coalesce(p_data->>'name',''))) not between 1 and 120 or p_data->>'name' ~ '[[:cntrl:]]') then raise exception 'Use a store name of 1–120 characters';end if;
  if p_data ? 'business_type' and not exists(select 1 from public.swift_store_categories where name=p_data->>'business_type' and active) then raise exception 'Choose an active business category';end if;
  if p_data ? 'phone' and length(coalesce(p_data->>'phone',''))>30 or p_data ? 'address' and length(coalesce(p_data->>'address',''))>300 or p_data ? 'description' and length(coalesce(p_data->>'description',''))>4000 then raise exception 'Shorten the phone, address or description';end if;
  foreach k in array array['logo','cover_image'] loop
   if p_data ? k and p_data->>k is not null then
    v:=p_data->>k;
    if length(v)>(case when k='logo' then 200000 else 1300000 end) or not(v ~ '^data:image/(png|jpeg|webp);base64,[A-Za-z0-9+/=]+$' or v ~ '^https://[^[:space:]<>]+$') then raise exception 'Use a JPG, PNG, WebP or secure image URL';end if;
   end if;
  end loop;
  if p_data ? 'tags' and (jsonb_typeof(p_data->'tags')<>'array' or jsonb_array_length(p_data->'tags')>6 or exists(select 1 from jsonb_array_elements(p_data->'tags') t where jsonb_typeof(t)<>'string' or length(t#>>'{}')>50)) then raise exception 'Use up to six short store labels';end if;
  if p_data ? 'latitude' or p_data ? 'longitude' then
   lat:=(p_data->>'latitude')::float8;lng:=(p_data->>'longitude')::float8;
   if (lat is null)<>(lng is null) or lat not between -90 and 90 or lng not between -180 and 180 then raise exception 'Enter both valid pickup coordinates';end if;
  end if;
  if p_data ? 'weekly_hours' and not public.swift_weekly_hours_valid(nullif(p_data->'weekly_hours','null'::jsonb)) then raise exception 'Check every day’s opening hours';end if;
  update public.swift_store_registry set name=case when p_data ? 'name' then trim(p_data->>'name') else name end,display_name=case when p_data ? 'name' then trim(p_data->>'name') else display_name end,business_type=coalesce(p_data->>'business_type',business_type),zone_id=z,logo=case when p_data ? 'logo' then p_data->>'logo' else logo end,updated_at=clock_timestamp() where category=p_category;
  insert into public.merchant_storefronts(category) values(p_category) on conflict do nothing;
  update public.merchant_storefronts set phone=case when p_data ? 'phone' then p_data->>'phone' else phone end,address=case when p_data ? 'address' then p_data->>'address' else address end,description=case when p_data ? 'description' then p_data->>'description' else description end,latitude=case when p_data ? 'latitude' then lat else latitude end,longitude=case when p_data ? 'longitude' then lng else longitude end,cover_image=case when p_data ? 'cover_image' then p_data->>'cover_image' else cover_image end,tags=case when p_data ? 'tags' then array(select jsonb_array_elements_text(p_data->'tags')) else tags end,opens_at=case when p_data ? 'opens_at' then nullif(p_data->>'opens_at','')::time else opens_at end,closes_at=case when p_data ? 'closes_at' then nullif(p_data->>'closes_at','')::time else closes_at end,auto_close=case when p_data ? 'auto_close' then (p_data->>'auto_close')::boolean else auto_close end,weekly_hours=case when p_data ? 'weekly_hours' then nullif(p_data->'weekly_hours','null'::jsonb) else weekly_hours end,entrance_enabled=case when coalesce(p_data->>'business_type',r.business_type) not in('Apparel','Tech','Pharmacy') then false else entrance_enabled end where category=p_category;
  if p_data ? 'is_open' then
   if p_data->>'is_open' not in('yes','no') then raise exception 'Choose open or closed';end if;
   update public.stores set is_open=p_data->>'is_open' where category=p_category;
  end if;
  if p_data ? 'status' and p_data->>'status' is distinct from r.status then
   if p_data->>'status' not in('live','paused') then raise exception 'Choose Published or Paused';end if;
   perform public.swift_store_publish(p_category,p_data->>'status'='live');
  end if;
  insert into public.swift_region_audit(actor_id,action,entity,detail) values(auth.uid(),'admin_store_edited',p_category,jsonb_build_object('fields',(select jsonb_agg(key) from jsonb_object_keys(p_data) key),'zone_id',z));
 end if;
 return (select to_jsonb(x) from(select reg.category,reg.name,reg.display_name,reg.business_type,reg.zone_id,reg.status,reg.logo,reg.updated_at,m.cover_image,m.phone,m.address,m.description,m.latitude,m.longitude,m.tags,m.opens_at,m.closes_at,m.auto_close,m.weekly_hours,s.is_open from public.swift_store_registry reg left join public.merchant_storefronts m using(category) left join public.stores s using(category) where reg.category=p_category)x);
end $$;
revoke all on function public.swift_admin_store_editor(text,jsonb) from public,anon;
grant execute on function public.swift_admin_store_editor(text,jsonb) to authenticated;

create or replace function public.swift_admin_store_logins(p_category text) returns jsonb language plpgsql stable security definer set search_path='' as $$
begin
 perform public.swift_admin_check_store(p_category);
 return coalesce((select jsonb_agg(jsonb_build_object('user_id',u.id,'email',u.email,'shared_stores',(select count(*) from public.merchant_members mm where mm.user_id=u.id)) order by u.email) from public.merchant_members m join auth.users u on u.id=m.user_id where m.category=p_category),'[]');
end $$;
revoke all on function public.swift_admin_store_logins(text) from public,anon;
grant execute on function public.swift_admin_store_logins(text) to authenticated;

-- Returns only a vetted merchant identity, never a caller-supplied arbitrary Auth user.
create or replace function public.swift_admin_store_login_target(p_category text,p_user uuid default null,p_request uuid default null) returns jsonb language plpgsql security definer set search_path='' as $$
declare a jsonb; u uuid; login text;
begin
 perform public.swift_admin_check_store(p_category);a:=public.swift_admin_portal_access();
 if p_user is not null then
  select m.user_id into u from public.merchant_members m where m.category=p_category and m.user_id=p_user;
  if u is null then raise exception 'This login is not linked to this store' using errcode='42501';end if;
 else
  if exists(select 1 from public.merchant_members where category=p_category) then raise exception 'Select the existing store login';end if;
  select id into u from auth.users where raw_app_meta_data->>'swift_store_login_request'=p_request::text and raw_app_meta_data->>'swift_store_login_category'=p_category and raw_app_meta_data->>'swift_admin_created_by'=auth.uid()::text;
 end if;
 if u is not null then
  if exists(select 1 from public.swift_admin_portal_members where user_id=u) or exists(select 1 from public.swift_region_staff where user_id=u) or exists(select 1 from public.profiles where id=u) then raise exception 'Use a dedicated merchant login; personal and staff accounts cannot be changed here' using errcode='42501';end if;
  if a->>'role'<>'owner' and exists(select 1 from public.merchant_members m left join public.swift_store_registry r using(category) where m.user_id=u and r.zone_id is distinct from a->>'zone_id') then raise exception 'This login is shared outside your area. Ask the owner to update it.' using errcode='42501';end if;
  select email into login from auth.users where id=u;
 end if;
 return jsonb_build_object('user_id',u,'email',login,'actor',auth.uid());
end $$;
revoke all on function public.swift_admin_store_login_target(text,uuid,uuid) from public,anon;
grant execute on function public.swift_admin_store_login_target(text,uuid,uuid) to authenticated;

create or replace function public.swift_admin_store_login_audit(p_category text,p_user uuid,p_request uuid,p_action text) returns void language plpgsql security definer set search_path='' as $$
begin
 perform public.swift_admin_store_login_target(p_category,p_user,p_request);
 if p_action not in('requested','updated') or p_request is null then raise exception 'Invalid login action';end if;
 if p_action='requested' then
  perform pg_advisory_xact_lock(hashtextextended('store-login:'||auth.uid()::text,0));
  if (select count(*) from public.swift_region_audit where actor_id=auth.uid() and action='store_login_requested' and created_at>now()-interval '10 minutes')>=12 then raise exception 'Too many login changes. Please wait a few minutes.';end if;
 end if;
 insert into public.swift_region_audit(actor_id,action,entity,detail) values(auth.uid(),'store_login_'||p_action,p_category,jsonb_build_object('user_id',p_user,'request_id',p_request));
end $$;
revoke all on function public.swift_admin_store_login_audit(text,uuid,uuid,text) from public,anon;
grant execute on function public.swift_admin_store_login_audit(text,uuid,uuid,text) to authenticated;

create or replace function public.swift_admin_store_login_attach(p_category text,p_user uuid,p_request uuid) returns void language plpgsql security definer set search_path='' as $$
begin
 perform public.swift_admin_check_store(p_category);
 perform pg_advisory_xact_lock(hashtextextended('store-login-create:'||p_category,0));
 if exists(select 1 from public.merchant_members where category=p_category and user_id<>p_user) then raise exception 'A login was added while this form was open. Reopen the store editor.';end if;
 if not exists(select 1 from auth.users where id=p_user and raw_app_meta_data->>'swift_store_login_request'=p_request::text and raw_app_meta_data->>'swift_store_login_category'=p_category and raw_app_meta_data->>'swift_admin_created_by'=auth.uid()::text) then raise exception 'Invalid merchant login' using errcode='42501';end if;
 insert into public.merchant_members(user_id,category) values(p_user,p_category) on conflict do nothing;
end $$;
revoke all on function public.swift_admin_store_login_attach(text,uuid,uuid) from public,anon;
grant execute on function public.swift_admin_store_login_attach(text,uuid,uuid) to authenticated;
commit;
