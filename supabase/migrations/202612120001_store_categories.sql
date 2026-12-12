begin;
create table public.swift_store_categories(
 name text primary key check(name=trim(name) and length(name) between 2 and 40 and lower(name)<>'general' and name !~ '[[:cntrl:]]'),
 position integer not null default 100,
 active boolean not null default true,
 created_at timestamptz not null default now()
);
create unique index swift_store_categories_name_ci on public.swift_store_categories(lower(name));
insert into public.swift_store_categories(name,position) select name,n::integer from unnest(array['Food','Cafes','Pharmacy','Apparel','Tech','Groceries','Shops']) with ordinality t(name,n);
insert into public.swift_store_categories(name) select distinct business_type from public.swift_store_registry on conflict(name) do nothing;
alter table public.swift_store_categories enable row level security;
create policy "public active store categories" on public.swift_store_categories for select to anon,authenticated using(active);
revoke all on public.swift_store_categories from anon,authenticated;
grant select on public.swift_store_categories to anon,authenticated;
alter table public.swift_store_registry add constraint swift_registry_business_category_fk foreign key(business_type) references public.swift_store_categories(name) on update cascade on delete restrict;

create function public.swift_admin_store_categories(p_action text default 'list',p_name text default null,p_value text default null)
returns jsonb language plpgsql security definer set search_path='' as $$
declare affected integer; target text:=trim(p_value); source text:=trim(p_name);
begin
 if auth.uid() is null or public.swift_admin_session() is not true then raise exception 'Administrator access required' using errcode='42501';end if;
 if p_action not in('list','add','rename','remove','assign') then raise exception 'Unknown category action';end if;
 if p_action<>'list' then
  perform pg_advisory_xact_lock(hashtextextended('swift-store-categories',0));
  if p_action in('add','rename') and (target is null or length(target) not between 2 and 40 or lower(target)='general' or target ~ '[[:cntrl:]]') then raise exception 'Use a category name of 2–40 characters. General is reserved.';end if;
  if p_action='add' then
   if exists(select 1 from public.swift_store_categories where lower(name)=lower(target) and active) then raise exception 'That category already exists';end if;
   update public.swift_store_categories set active=true where lower(name)=lower(target);
   if not found then insert into public.swift_store_categories(name,position) select target,coalesce(max(position),0)+1 from public.swift_store_categories;end if;
  elsif p_action='rename' then
   if exists(select 1 from public.swift_store_categories where lower(name)=lower(target) and name<>source) then raise exception 'That category already exists';end if;
   update public.swift_store_categories set name=target where name=source and active;
   if not found then raise exception 'Category no longer exists. Refresh and try again.';end if;
  elsif p_action='remove' then
   perform 1 from public.swift_store_categories where name=source and active for update;
   if not found then raise exception 'Category no longer exists. Refresh and try again.';end if;
   if exists(select 1 from public.swift_store_registry where business_type=source) then raise exception 'Move this category''s stores to another category first.';end if;
   update public.swift_store_categories set active=false where name=source;
  elsif p_action='assign' then
   perform 1 from public.swift_store_categories where name=target and active for share;
   if not found then raise exception 'Choose an active category';end if;
   update public.swift_store_registry set business_type=target,updated_at=now() where category=source;
   if not found then raise exception 'Store no longer exists';end if;
  end if;
  insert into public.swift_region_audit(actor_id,action,entity,detail) values(auth.uid(),'category_'||p_action,coalesce(source,target),jsonb_build_object('name',source,'value',target));
 end if;
 return jsonb_build_object(
 'categories',coalesce((select jsonb_agg(jsonb_build_object('name',c.name,'position',c.position,'store_count',(select count(*) from public.swift_store_registry r where r.business_type=c.name)) order by c.position,c.name) from public.swift_store_categories c where c.active),'[]'::jsonb),
 'stores',coalesce((select jsonb_agg(jsonb_build_object('category',category,'name',name,'business_type',business_type) order by name) from public.swift_store_registry),'[]'::jsonb));
end $$;
revoke all on function public.swift_admin_store_categories(text,text,text) from public,anon;
grant execute on function public.swift_admin_store_categories(text,text,text) to authenticated;
do $$
declare definition text;old_clause text:='if coalesce(p_data->>''business_type'','''') not in(''Food'',''Cafes'',''Pharmacy'',''Groceries'',''Shops'',''Apparel'',''Tech'') then raise exception ''Choose a business category'';end if;';
begin
 definition:=pg_get_functiondef('public.swift_store_register(uuid,jsonb)'::regprocedure);
 if position(old_clause in definition)=0 then raise exception 'Store registration validation changed; migration stopped';end if;
 definition:=replace(definition,old_clause,'perform 1 from public.swift_store_categories where name=p_data->>''business_type'' and active for share; if not found then raise exception ''Choose an active business category'';end if;');
 execute definition;
end $$;
commit;
begin;
do $$
declare definition text;old_clause text:='if coalesce(p_data->>''business_type'','''') not in(''Food'',''Cafes'',''Pharmacy'',''Groceries'',''Shops'',''Apparel'',''Tech'') then raise exception ''Choose a business category'';end if;';
begin
 definition:=pg_get_functiondef('public.swift_admin_quick_store_internal(uuid,uuid,jsonb)'::regprocedure);
 if position(old_clause in definition)=0 then raise exception 'Quick store validation changed';end if;
 execute replace(definition,old_clause,'perform 1 from public.swift_store_categories where name=p_data->>''business_type'' and active for share; if not found then raise exception ''Choose an active business category'';end if;');
 definition:=pg_get_functiondef('public.swift_store_set_business_type(text,text)'::regprocedure);
 old_clause:='if p_type is null or p_type not in(''Food'',''Cafes'',''Pharmacy'',''Apparel'',''Tech'',''Groceries'',''Shops'') then raise exception ''Choose a store category'';end if;';
 if position(old_clause in definition)=0 then raise exception 'Store category validation changed';end if;
 execute replace(definition,old_clause,'perform 1 from public.swift_store_categories where name=p_type and active for share; if not found then raise exception ''Choose an active store category'';end if;');
end $$;
commit;
begin;
do $$
declare definition text;
begin
 definition:=pg_get_functiondef('public.swift_admin_store_categories(text,text,text)'::regprocedure);
 definition:=replace(definition,'update public.swift_store_registry set business_type=target,updated_at=now() where category=source;','perform public.swift_store_set_business_type(source,target);');
 definition:=replace(definition,'if not found then raise exception ''Store no longer exists'';end if;','');
 execute definition;
end $$;
commit;