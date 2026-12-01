
-- Existing area and merchant permissions remain authoritative.
create or replace function public.swift_admin_store_delivery_fees(p_zone text,p_data jsonb default null)
returns jsonb language plpgsql security definer set search_path='' as $$
declare z text:=public.swift_admin_effective_zone(p_zone);cat text;fee numeric;result jsonb;
begin
 if z is null then raise exception 'Choose one service area';end if;
 if p_data is not null then
  cat:=p_data->>'category';
  if not exists(select 1 from public.swift_store_registry where category=cat and zone_id=z)
     and not(cat='Snack' and z='orange-walk') then
   raise exception 'Store not found in your service area' using errcode='42501';
  end if;
  if cat=any(array['Drink','Household','Hygiene','Vegetables','Treats']) then
   raise exception 'Use the Local shopping fee for snacks, drinks and essentials';
  end if;
  if not(p_data ? 'fee_cents') then raise exception 'Choose a fee or reset to area pricing';end if;
  if p_data->'fee_cents'<>'null'::jsonb then
   if jsonb_typeof(p_data->'fee_cents') is distinct from 'number' then raise exception 'Enter valid cents';end if;
   fee:=(p_data->>'fee_cents')::numeric;
   if fee<>trunc(fee) or fee not between 0 and 100000 then raise exception 'Use BZ$0 to BZ$1000 with at most two decimal places';end if;
   fee:=fee/100;
  end if;
  insert into public.swift_merchant_delivery(category,fee,updated_by) values(cat,fee,auth.uid())
  on conflict(category) do update set fee=excluded.fee,updated_by=excluded.updated_by,updated_at=now();
  insert into public.swift_region_audit(actor_id,action,entity,detail) values(auth.uid(),'store_delivery_fee',cat,p_data||jsonb_build_object('zone_id',z));
 end if;
 select coalesce(jsonb_agg(jsonb_build_object('category',s.category,'name',s.name,'fee_cents',round(d.fee*100)::integer,'updated_at',d.updated_at) order by s.name),'[]'::jsonb) into result
 from (
 select category,name from public.swift_store_registry where zone_id=z and not(category=any(array['Snack','Drink','Household','Hygiene','Vegetables','Treats']))
 union all select 'Snack','Local shopping · snacks, drinks & essentials' where z='orange-walk'
 )s left join public.swift_merchant_delivery d on d.category=s.category;
 return jsonb_build_object('stores',result,'multi_store_fee_cents',400,'zone_id',z);
end $$;
revoke all on function public.swift_admin_store_delivery_fees(text,jsonb) from public,anon;
grant execute on function public.swift_admin_store_delivery_fees(text,jsonb) to authenticated;

create or replace function public.swift_region_quote(p_items jsonb,p_coordinates text)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare q jsonb;r public.swift_delivery_fee_settings;normal integer;offered integer;fee integer;n integer;offer_on boolean;store_count integer;store_key text;store_fee numeric;
begin
 q:=public.swift_region_quote_before_admin_fees(p_items,p_coordinates);
 select * into r from public.swift_delivery_fee_settings where zone_id=q->>'zone_id';
 n:=coalesce((q->>'pickup_count')::integer,(select count(distinct case when nullif(i->>'offer_id','') is not null then 'offer:'||(i->>'offer_id') when i->>'category'=any(array['Snack','Drink','Household','Hygiene','Vegetables','Treats']) then 'Snack' else i->>'category' end)::integer from jsonb_array_elements(p_items)i));
 n:=greatest(1,n);normal:=(q->>'fee_cents')::integer;
 if r.custom_enabled then normal:=r.base_cents+greatest(n-1,0)*r.stop_cents;end if;
 offered:=r.offer_base_cents+greatest(n-1,0)*r.offer_stop_cents;
 offer_on:=coalesce(r.offer_enabled and (r.offer_ends_at is null or now()<r.offer_ends_at) and offered<normal,false);
 fee:=case when offer_on then offered else normal end;
 select count(distinct k)::int,min(k) into store_count,store_key from (
 select case when i->>'category'=any(array['Snack','Drink','Household','Hygiene','Vegetables','Treats']) then 'Snack' else i->>'category' end k from jsonb_array_elements(p_items)i
 ) stores;
 if store_count>1 then
  normal:=greatest(normal,400);
  return q||jsonb_build_object('fee_cents',400,'normal_fee_cents',normal,'savings_cents',normal-400,'offer_active',normal>400,'pickup_count',n,'store_count',store_count,'base_fee_cents',400,'extra_stop_fee_cents',0,'nearby_extra_stops',0,'cross_town_extra_stops',0,'pricing_kind','multi_store_flat','pricing_version','store-fees-20261201','offer_ends_at',null,'fee_settings_updated_at',r.updated_at);
 end if;
 select d.fee into store_fee from public.swift_merchant_delivery d where d.category=store_key;
 if store_fee is not null then
  fee:=round(store_fee*100)::integer;normal:=greatest(normal,fee);
  return q||jsonb_build_object('fee_cents',fee,'normal_fee_cents',normal,'savings_cents',normal-fee,'offer_active',normal>fee,'pickup_count',n,'store_count',store_count,'base_fee_cents',fee,'extra_stop_fee_cents',0,'nearby_extra_stops',0,'cross_town_extra_stops',0,'pricing_kind','store_override','pricing_version','store-fees-20261201','offer_ends_at',null,'fee_settings_updated_at',(select updated_at from public.swift_merchant_delivery where category=store_key));
 end if;
 return q||jsonb_build_object('fee_cents',fee,'normal_fee_cents',normal,'savings_cents',normal-fee,'offer_active',offer_on,'pickup_count',n,'store_count',store_count,'base_fee_cents',case when offer_on then r.offer_base_cents when r.custom_enabled then r.base_cents else (q->>'base_fee_cents')::int end,'extra_stop_fee_cents',case when offer_on then (n-1)*r.offer_stop_cents when r.custom_enabled then (n-1)*r.stop_cents else (q->>'extra_stop_fee_cents')::int end,'offer_ends_at',r.offer_ends_at,'fee_settings_updated_at',r.updated_at);
end $$;
revoke all on function public.swift_region_quote(jsonb,text) from public;
grant execute on function public.swift_region_quote(jsonb,text) to anon,authenticated;
