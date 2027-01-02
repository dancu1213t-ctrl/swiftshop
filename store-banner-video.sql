begin;
alter table public.merchant_storefronts add column if not exists cover_video text;
alter table public.merchant_storefronts add column if not exists cover_media_type text not null default 'image';
alter table public.merchant_storefronts add constraint swift_store_cover_kind check (cover_media_type in ('image','video'));
alter table public.merchant_storefronts add constraint swift_store_cover_video_url check (cover_video is null or (length(cover_video)<=2048 and cover_video ~* '^https://[a-z0-9][a-z0-9.-]+(:443)?/[^[:space:]<>#]*[.](mp4|webm)([?][^[:space:]<>#]*)?$'));
alter table public.merchant_storefronts add constraint swift_store_cover_video_fallback check (cover_media_type<>'video' or (cover_video is not null and length(coalesce(cover_image,''))>0));
CREATE OR REPLACE FUNCTION public.swift_admin_store_editor(p_category text, p_data jsonb DEFAULT NULL::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare r public.swift_store_registry; a jsonb; k text; z text; lat float8; lng float8; h jsonb; v text;
begin
 perform public.swift_admin_check_store(p_category);a:=public.swift_admin_portal_access();
 select * into r from public.swift_store_registry where category=p_category for update;
 if not found then raise exception 'Store not found';end if;
 if p_data is not null then
  if jsonb_typeof(p_data)<>'object' or octet_length(p_data::text)>1800000 then raise exception 'Store details are too large';end if;
  for k in select jsonb_object_keys(p_data) loop
   if k<>all(array['version','name','business_type','zone_id','phone','address','description','latitude','longitude','logo','cover_image','cover_video','cover_media_type','tags','opens_at','closes_at','auto_close','weekly_hours','is_open','status']) then raise exception 'Unsupported store field: %',k;end if;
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
  update public.merchant_storefronts set phone=case when p_data ? 'phone' then p_data->>'phone' else phone end,address=case when p_data ? 'address' then p_data->>'address' else address end,description=case when p_data ? 'description' then p_data->>'description' else description end,latitude=case when p_data ? 'latitude' then lat else latitude end,longitude=case when p_data ? 'longitude' then lng else longitude end,cover_image=case when p_data ? 'cover_image' then p_data->>'cover_image' else cover_image end,cover_video=case when p_data ? 'cover_video' then nullif(trim(p_data->>'cover_video'),'') else cover_video end,cover_media_type=case when p_data ? 'cover_media_type' then p_data->>'cover_media_type' else cover_media_type end,tags=case when p_data ? 'tags' then array(select jsonb_array_elements_text(p_data->'tags')) else tags end,opens_at=case when p_data ? 'opens_at' then nullif(p_data->>'opens_at','')::time else opens_at end,closes_at=case when p_data ? 'closes_at' then nullif(p_data->>'closes_at','')::time else closes_at end,auto_close=case when p_data ? 'auto_close' then (p_data->>'auto_close')::boolean else auto_close end,weekly_hours=case when p_data ? 'weekly_hours' then nullif(p_data->'weekly_hours','null'::jsonb) else weekly_hours end,entrance_enabled=case when coalesce(p_data->>'business_type',r.business_type) not in('Apparel','Tech','Pharmacy') then false else entrance_enabled end where category=p_category;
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
 return (select to_jsonb(x) from(select reg.category,reg.name,reg.display_name,reg.business_type,reg.zone_id,reg.status,reg.logo,reg.updated_at,m.cover_image,m.cover_video,m.cover_media_type,m.phone,m.address,m.description,m.latitude,m.longitude,m.tags,m.opens_at,m.closes_at,m.auto_close,m.weekly_hours,s.is_open from public.swift_store_registry reg left join public.merchant_storefronts m using(category) left join public.stores s using(category) where reg.category=p_category)x);
end $function$;
notify pgrst,'reload schema';
commit;