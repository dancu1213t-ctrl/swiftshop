
create table if not exists swift_pricing_private.discount_campaigns (
 id uuid primary key default gen_random_uuid(), zone_id text not null references public.swift_service_zones(id),
 category text, title text not null check(length(title) between 1 and 160),
 target text not null check(target in ('delivery','products','offers')),
 mode text not null check(mode in ('percent','amount','fixed_fee')),
 value integer not null check(value between 0 and 100000),
 enabled boolean not null default false, starts_at timestamptz not null default now(),ends_at timestamptz,
 product_ids text[] not null default '{}',offer_ids uuid[] not null default '{}',
 updated_by uuid references auth.users(id),updated_at timestamptz not null default now(),
 check(ends_at is null or ends_at>starts_at),check(mode<>'percent' or value<=10000),
 check(target='delivery' or (mode='percent' and category is not null))
);
alter table swift_pricing_private.discount_campaigns enable row level security;
revoke all on swift_pricing_private.discount_campaigns from public,anon,authenticated;
create index if not exists discount_campaigns_scope on swift_pricing_private.discount_campaigns(zone_id,category,target) where enabled;

create or replace function swift_pricing_private.discount_cents(base integer,mode text,value integer)
returns integer language sql immutable set search_path='' as $$select greatest(0,case mode when 'percent' then round(base::numeric*(10000-value)/10000)::integer when 'amount' then base-value when 'fixed_fee' then least(base,value) else base end)$$;

create or replace function public.swift_discount_item_cents(p_category text,p_product text,p_offer uuid,p_base integer)
returns integer language sql stable security definer set search_path='' as $$
select least(p_base,coalesce(min(swift_pricing_private.discount_cents(p_base,c.mode,c.value)),p_base))
from swift_pricing_private.discount_campaigns c
where c.enabled and c.starts_at<=now() and (c.ends_at is null or c.ends_at>now()) and c.category=p_category
and ((c.target='products' and p_offer is null and p_product=any(c.product_ids)) or (c.target='offers' and p_offer=any(c.offer_ids)))
$$;
revoke all on function public.swift_discount_item_cents(text,text,uuid,integer) from public;
grant execute on function public.swift_discount_item_cents(text,text,uuid,integer) to anon,authenticated,service_role;

create or replace function public.swift_public_discounts()
returns jsonb language sql stable security definer set search_path='' as $$
select coalesce(jsonb_agg(jsonb_build_object('id',id,'zone_id',zone_id,'category',category,'title',title,'target',target,'mode',mode,'value',value,'starts_at',starts_at,'ends_at',ends_at,'product_ids',product_ids,'offer_ids',offer_ids) order by id),'[]'::jsonb)
from swift_pricing_private.discount_campaigns where enabled and starts_at<=now() and (ends_at is null or ends_at>now())
$$;
revoke all on function public.swift_public_discounts() from public;
grant execute on function public.swift_public_discounts() to anon,authenticated,service_role;

create or replace function public.swift_admin_discounts(p_zone text,p_data jsonb default null)
returns jsonb language plpgsql security definer set search_path='' as $$
declare z text:=public.swift_admin_effective_zone(p_zone);r swift_pricing_private.discount_campaigns;old swift_pricing_private.discount_campaigns;pid text;oid uuid;out jsonb;
begin
 if z is null then raise exception 'Choose a service area';end if;
 if p_data is not null then
  if nullif(p_data->>'id','') is not null then select * into old from swift_pricing_private.discount_campaigns where id=(p_data->>'id')::uuid for update;if not found or old.zone_id<>z then raise exception 'Discount not found in your assigned area' using errcode='42501';end if;end if;
  r.id:=coalesce(old.id,gen_random_uuid());r.zone_id:=z;r.category:=nullif(trim(p_data->>'category'),'');r.title:=trim(p_data->>'title');r.target:=p_data->>'target';r.mode:=p_data->>'mode';
  if jsonb_typeof(p_data->'enabled') is distinct from 'boolean' or jsonb_typeof(p_data->'value') is distinct from 'number' or (p_data->>'value')::numeric<>trunc((p_data->>'value')::numeric) then raise exception 'Choose an enabled state and a valid discount';end if;
  r.value:=(p_data->>'value')::int;r.enabled:=(p_data->>'enabled')::boolean;r.starts_at:=coalesce(nullif(p_data->>'starts_at','')::timestamptz,now());r.ends_at:=nullif(p_data->>'ends_at','')::timestamptz;
  r.product_ids:=array(select jsonb_array_elements_text(coalesce(p_data->'product_ids','[]')));r.offer_ids:=array(select jsonb_array_elements_text(coalesce(p_data->'offer_ids','[]'))::uuid);
  if r.category is not null and not exists(select 1 from public.swift_store_registry s where s.category=r.category and s.zone_id=z) then raise exception 'Choose a store in your service area';end if;
  if length(coalesce(r.title,'')) not between 1 and 160 or r.target not in('delivery','products','offers') or r.mode not in('percent','amount','fixed_fee') or r.value not between 0 and 100000 or (r.mode='percent' and r.value>10000) or (r.ends_at is not null and r.ends_at<=r.starts_at) or (r.enabled and r.ends_at<=now()) then raise exception 'Check the title, discount amount and dates';end if;
  if r.target<>'delivery' and (r.mode<>'percent' or r.category is null) then raise exception 'Item discounts need a store and percentage';end if;
  if cardinality(r.product_ids)>2000 or cardinality(r.offer_ids)>200 then raise exception 'Choose fewer items';end if;
  foreach pid in array r.product_ids loop if not exists(select 1 from public.products p where p.id=pid and p.category=r.category) then raise exception 'A selected product is not in this store';end if;end loop;
  foreach oid in array r.offer_ids loop if not exists(select 1 from public.swift_store_offers o join public.swift_store_registry s on s.category=o.category where o.id=oid and s.zone_id=z and (r.category is null or o.category=r.category)) then raise exception 'A selected SwiftOffer is not in this area or store';end if;end loop;
  if r.enabled and ((r.target='products' and cardinality(r.product_ids)=0) or (r.target='offers' and cardinality(r.offer_ids)=0)) then raise exception 'Select at least one eligible item or offer';end if;
  insert into swift_pricing_private.discount_campaigns(id,zone_id,category,title,target,mode,value,enabled,starts_at,ends_at,product_ids,offer_ids,updated_by)
  values(r.id,z,r.category,r.title,r.target,r.mode,r.value,r.enabled,r.starts_at,r.ends_at,r.product_ids,r.offer_ids,auth.uid())
  on conflict(id) do update set category=excluded.category,title=excluded.title,target=excluded.target,mode=excluded.mode,value=excluded.value,enabled=excluded.enabled,starts_at=excluded.starts_at,ends_at=excluded.ends_at,product_ids=excluded.product_ids,offer_ids=excluded.offer_ids,updated_at=now(),updated_by=auth.uid();
  insert into public.swift_region_audit(actor_id,action,entity,detail) values(auth.uid(),'discount_campaign',r.id::text,p_data||jsonb_build_object('zone_id',z));
 end if;
 select coalesce(jsonb_agg(to_jsonb(c)-'updated_by' order by c.updated_at desc),'[]') into out from swift_pricing_private.discount_campaigns c where c.zone_id=z;
 return jsonb_build_object('campaigns',out,'zone_id',z);
end; $$;
revoke all on function public.swift_admin_discounts(text,jsonb) from public,anon;
grant execute on function public.swift_admin_discounts(text,jsonb) to authenticated;

create or replace function public.swift_admin_discount_items(p_zone text,p_category text)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare z text:=public.swift_admin_effective_zone(p_zone);
begin
 if z is null or not exists(select 1 from public.swift_store_registry where category=p_category and zone_id=z) then raise exception 'Choose a store in your assigned service area' using errcode='42501';end if;
 return jsonb_build_object('products',(select coalesce(jsonb_agg(jsonb_build_object('id',id,'name',name,'price',price,'active',active) order by name),'[]') from public.products where category=p_category),'offers',(select coalesce(jsonb_agg(jsonb_build_object('id',id,'title',title,'published',published,'delivery_fee_cents',delivery_fee_cents,'swift_promo',swift_promo) order by title),'[]') from public.swift_store_offers where category=p_category));
end; $$;
revoke all on function public.swift_admin_discount_items(text,text) from public,anon;
grant execute on function public.swift_admin_discount_items(text,text) to authenticated;

create or replace function public.swift_admin_offer_delivery(p_zone text,p_offer uuid,p_fee integer)
returns void language plpgsql security definer set search_path='' as $$
declare z text:=public.swift_admin_effective_zone(p_zone);o public.swift_store_offers;
begin
 select f.* into o from public.swift_store_offers f join public.swift_store_registry s on s.category=f.category where f.id=p_offer and s.zone_id=z for update of f;
 if not found then raise exception 'Choose a SwiftOffer in your assigned area' using errcode='42501';end if;
 if not o.swift_promo then raise exception 'Only SwiftShop promos have their own delivery fee; use a delivery discount for other offers';end if;
 if p_fee is not null and p_fee not between 0 and 100000 then raise exception 'Use BZ$0 to BZ$1000';end if;
 update public.swift_store_offers set delivery_fee_cents=p_fee,updated_at=now() where id=p_offer;
 insert into public.swift_region_audit(actor_id,action,entity,detail) values(auth.uid(),'offer_delivery_fee',p_offer::text,jsonb_build_object('zone_id',z,'fee_cents',p_fee));
end; $$;
revoke all on function public.swift_admin_offer_delivery(text,uuid,integer) from public,anon;
grant execute on function public.swift_admin_offer_delivery(text,uuid,integer) to authenticated;

create or replace function public.swift_region_quote_base_delivery(p_items jsonb,p_coordinates text)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare q jsonb;r public.swift_delivery_fee_settings;n integer;normal integer;fee integer;offered integer;active boolean:=false;store_count integer;store_key text;store_fee numeric;
begin
 q:=public.swift_region_quote_before_admin_fees(p_items,p_coordinates);
 select * into r from public.swift_delivery_fee_settings where zone_id=q->>'zone_id';
 n:=coalesce((q->>'pickup_count')::integer,(select count(distinct case when nullif(i->>'offer_id','') is not null then 'offer:'||(i->>'offer_id') when i->>'category'=any(array['Snack','Drink','Household','Hygiene','Vegetables','Treats']) then 'Snack' else i->>'category' end)::integer from jsonb_array_elements(p_items)i));n:=greatest(1,n);
 normal:=(q->>'fee_cents')::int;
 if r.custom_enabled then normal:=r.base_cents+greatest(n-1,0)*r.stop_cents;end if;
 select count(distinct k)::int,min(k) into store_count,store_key from(select case when i->>'category'=any(array['Snack','Drink','Household','Hygiene','Vegetables','Treats']) then 'Snack' else i->>'category' end k from jsonb_array_elements(p_items)i)s;
 if store_count=1 and (store_key<>'Snack' or q->>'zone_id'='orange-walk') then select d.fee into store_fee from public.swift_merchant_delivery d where d.category=store_key;if store_fee is not null then normal:=round(store_fee*100)::int;end if;end if;
 fee:=normal;offered:=r.offer_base_cents+greatest(n-1,0)*r.offer_stop_cents;
 if coalesce(r.offer_enabled and (r.offer_ends_at is null or now()<r.offer_ends_at) and offered<normal,false) then fee:=offered;active:=true;end if;
 return q||jsonb_build_object('fee_cents',fee,'normal_fee_cents',normal,'savings_cents',normal-fee,'offer_active',active,'pickup_count',n,'store_count',store_count,'pricing_kind',case when active then 'area_delivery_offer' when store_fee is not null then 'store_override' when r.custom_enabled then 'area_custom' else 'standard_route' end,'pricing_version','admin-discounts-20261230','offer_ends_at',case when active then r.offer_ends_at end,'fee_settings_updated_at',r.updated_at,
 'base_fee_cents',case when active then r.offer_base_cents when store_fee is not null then normal when r.custom_enabled then r.base_cents else (q->>'base_fee_cents')::int end,
 'extra_stop_fee_cents',case when active then (n-1)*r.offer_stop_cents when store_fee is not null then 0 when r.custom_enabled then (n-1)*r.stop_cents else (q->>'extra_stop_fee_cents')::int end);
end; $$;

create or replace function swift_pricing_private.delivery_discount(q jsonb,items jsonb)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare c swift_pricing_private.discount_campaigns;base integer:=coalesce((q->>'normal_fee_cents')::int,(q->>'fee_cents')::int);fee integer:=(q->>'fee_cents')::int;v integer;best swift_pricing_private.discount_campaigns;
begin
 for c in select * from swift_pricing_private.discount_campaigns d where d.zone_id=q->>'zone_id' and d.target='delivery' and d.enabled and d.starts_at<=now() and(d.ends_at is null or d.ends_at>now()) and(d.category is null or exists(select 1 from jsonb_array_elements(items)i where i->>'category'=d.category)) and(cardinality(d.offer_ids)=0 or exists(select 1 from jsonb_array_elements(items)i where nullif(i->>'offer_id','')::uuid=any(d.offer_ids))) order by d.id loop
 v:=swift_pricing_private.discount_cents(base,c.mode,c.value);if v<fee then fee:=v;best:=c;end if;
 end loop;
 if best.id is null then return q;end if;
 return q||jsonb_build_object('fee_cents',fee,'normal_fee_cents',base,'savings_cents',base-fee,'offer_active',true,'delivery_campaign_id',best.id,'delivery_discount_title',best.title,'offer_ends_at',best.ends_at,'pricing_kind','delivery_campaign','fee_settings_updated_at',best.updated_at);
end; $$;
CREATE OR REPLACE FUNCTION public.swift_region_quote(p_items jsonb, p_coordinates text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare q jsonb;promo_fee integer;promo_id uuid;promo_end timestamptz;promo_updated timestamptz;baseline integer;
begin
 q:=public.swift_region_quote_base_delivery(p_items,p_coordinates);
 if (q->>'store_count')::int<>1 then return swift_pricing_private.delivery_discount(q,p_items);end if;
 select o.delivery_fee_cents,o.id,o.ends_at,o.updated_at into promo_fee,promo_id,promo_end,promo_updated
 from public.swift_store_offers o
 where o.swift_promo and o.delivery_fee_cents is not null and o.published
 and o.starts_at<=now() and (o.ends_at is null or o.ends_at>now())
 and coalesce((o.order_config->>'enabled')::boolean,false)
 and exists(select 1 from jsonb_array_elements(p_items)i where i->>'offer_id'=o.id::text and i->>'category'=o.category and coalesce((i->>'quantity')::numeric,1)>0)
 order by o.delivery_fee_cents,o.id limit 1;
 if promo_fee is null or promo_fee>=(q->>'fee_cents')::int then return swift_pricing_private.delivery_discount(q,p_items);end if;
 baseline:=coalesce((q->>'normal_fee_cents')::int,(q->>'fee_cents')::int);
 q:=q||jsonb_build_object('fee_cents',promo_fee,'base_fee_cents',promo_fee,'extra_stop_fee_cents',0,
 'normal_fee_cents',baseline,'savings_cents',greatest(0,baseline-promo_fee),'offer_active',true,
 'promo_delivery_active',true,'delivery_offer_id',promo_id,'offer_ends_at',promo_end,
 'nearby_extra_stops',0,'cross_town_extra_stops',0,'pricing_kind','promo_delivery',
 'pricing_version','promo-fees-20261202','fee_settings_updated_at',promo_updated);
 return swift_pricing_private.delivery_discount(q,p_items);
end; $function$
;
CREATE OR REPLACE FUNCTION public.swift_product_checkout_price(p products, chosen jsonb)
 RETURNS numeric
 LANGUAGE plpgsql
 STABLE
 SET search_path TO ''
AS $function$declare extra jsonb;begin
 if jsonb_typeof(chosen) is distinct from 'object' then raise exception 'Choose valid product options';end if;
 if not chosen ? 'addon_id' then return public.swift_discount_item_cents(p.category,p.id,null,round(p.price*100)::integer)::numeric/100;end if;
 if jsonb_typeof(chosen->'addon_id') is distinct from 'string' then raise exception 'Choose a valid extra';end if;
 select value into extra from jsonb_array_elements(coalesce(p.catalog_details->'addons','[]')) where value->>'id'=chosen->>'addon_id';
 if extra is null then raise exception 'This extra changed. Reopen the product';end if;
 return public.swift_discount_item_cents(p.category,p.id,null,round(p.price*100)::integer)::numeric/100+(extra->>'price_cents')::numeric/100;
end; $function$
;
CREATE OR REPLACE FUNCTION public.swift_validate_offer_item_quantities(p_items jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare item jsonb;r public.swift_store_offers;cfg jsonb;choice jsonb;grp jsonb;v_price bigint;n integer;
begin
 if jsonb_typeof(p_items) is distinct from 'array' or jsonb_array_length(p_items)>100 then raise exception 'Invalid order items';end if;
 for item in select value from jsonb_array_elements(p_items) where value ? 'offer_quantity_mode' loop
  if item->>'offer_quantity_mode' is distinct from 'individual' or nullif(item->>'offer_id','') is null then raise exception 'Invalid offer quantity mode';end if;
  select * into r from public.swift_store_offers where id=(item->>'offer_id')::uuid;
  if not found or not r.published or r.starts_at>now() or (r.ends_at is not null and r.ends_at<=now()) or r.category is distinct from item->>'category' then raise exception 'This offer is no longer available';end if;
  cfg:=r.order_config;if coalesce((cfg->>'enabled')::boolean,false) is not true then raise exception 'Offer ordering unavailable';end if;
  if jsonb_typeof(item->'offer_choices') is distinct from 'array' or jsonb_array_length(item->'offer_choices')<>0 then raise exception 'Invalid offer selections';end if;
  if nullif(item->>'offer_option_id','') is not null then
   if nullif(item->>'offer_extra_group_id','') is not null or nullif(item->>'offer_extra_choice_id','') is not null then raise exception 'Invalid offer item';end if;
   select value into choice from jsonb_array_elements(cfg->'options') where value->>'id'=item->>'offer_option_id';
  else
   select value into grp from jsonb_array_elements(cfg->'groups') where value->>'id'=item->>'offer_extra_group_id';
   if grp is null then raise exception 'Extras group changed';end if;
   select value into choice from jsonb_array_elements(grp->'choices') where value->>'id'=item->>'offer_extra_choice_id';
  end if;
  if choice is null then raise exception 'Offer item changed';end if;v_price:=(choice->>'price_cents')::bigint;
  if nullif(item->>'offer_option_id','') is not null then v_price:=public.swift_discount_item_cents(r.category,null,r.id,v_price::integer);end if;
  if coalesce(item->>'quantity','')!~'^[0-9]+$' or (item->>'quantity')::numeric not between 1 and 100 or coalesce(item->>'price','')!~'^[0-9]+([.][0-9]+)?$' or (item->>'price')::numeric*100<>v_price then raise exception 'Offer price or quantity changed. Review your cart';end if;
  if exists(select 1 from jsonb_array_elements(p_items) x where x->>'offer_id'=r.id::text and x->>'offer_quantity_mode' is distinct from 'individual') then raise exception 'Remove the older version of this offer from your cart';end if;
  if not exists(select 1 from jsonb_array_elements(p_items) x where x->>'offer_id'=r.id::text and nullif(x->>'offer_option_id','') is not null) then raise exception 'Choose at least one main item for this offer';end if;
  for grp in select value from jsonb_array_elements(cfg->'groups') loop
   select count(distinct x->>'offer_extra_choice_id') into n from jsonb_array_elements(p_items) x where x->>'offer_id'=r.id::text and x->>'offer_extra_group_id'=grp->>'id';
   if n<(grp->>'min')::integer or n>(grp->>'max')::integer then raise exception 'Review the extras selected for this offer';end if;
  end loop;
 end loop;
end; $function$
;
CREATE OR REPLACE FUNCTION public.swift_validate_order_offer_prices()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare item jsonb;r public.swift_store_offers;config jsonb;o jsonb;g jsonb;c jsonb;pick jsonb;price bigint;n integer;seen text[];
begin
 perform public.swift_validate_offer_item_quantities(coalesce(new.snapshot->'items','[]'::jsonb));
 for item in select value from jsonb_array_elements(coalesce(new.snapshot->'items','[]'::jsonb)) loop
 if item->>'offer_quantity_mode'='individual' then continue;end if;
 if nullif(item->>'offer_id','') is null then continue;end if;
 select * into r from public.swift_store_offers where id=(item->>'offer_id')::uuid;
 if not found or not r.published or r.starts_at>now() or (r.ends_at is not null and r.ends_at<=now()) or r.category is distinct from item->>'category' then raise exception 'This offer is no longer available';end if;
 config:=r.order_config;if coalesce((config->>'enabled')::boolean,false) is not true then raise exception 'Offer ordering unavailable';end if;
 select value into o from jsonb_array_elements(config->'options') where value->>'id'=item->>'offer_option_id';if o is null then raise exception 'Offer option changed';end if;price:=public.swift_discount_item_cents(r.category,null,r.id,(o->>'price_cents')::integer);
 if jsonb_typeof(item->'offer_choices') is distinct from 'array' then raise exception 'Invalid offer selections';end if;
 seen:=array[]::text[];
 for pick in select value from jsonb_array_elements(item->'offer_choices') loop
 if ((pick->>'group_id')||':'||(pick->>'choice_id'))=any(seen) then raise exception 'Duplicate selection';end if;seen:=array_append(seen,(pick->>'group_id')||':'||(pick->>'choice_id'));
 select value into g from jsonb_array_elements(config->'groups') where value->>'id'=pick->>'group_id';if g is null then raise exception 'Extras group changed';end if;
 select value into c from jsonb_array_elements(g->'choices') where value->>'id'=pick->>'choice_id';if c is null then raise exception 'Extras choice changed';end if;price:=price+(c->>'price_cents')::bigint;
 end loop;
 for g in select value from jsonb_array_elements(config->'groups') loop
 select count(*) into n from jsonb_array_elements(item->'offer_choices') where value->>'group_id'=g->>'id';if n<(g->>'min')::integer or n>(g->>'max')::integer then raise exception 'Review your offer selections';end if;
 end loop;
 if coalesce(item->>'quantity','')!~'^[0-9]+$' or coalesce(item->>'price','')!~'^[0-9]+([.][0-9]+)?$' or (item->>'quantity')::numeric<1 or (item->>'quantity')::numeric>1000 or (item->>'price')::numeric*100<>price then raise exception 'Offer price changed. Remove it from your cart and choose again';end if;
 end loop;return new;
end; $function$
;

create or replace function public.swift_checkout_line_cents(line jsonb)
returns bigint language plpgsql stable security definer set search_path='' as $$
declare p public.products;o public.swift_store_offers;v jsonb;g jsonb;c jsonb;total bigint;
begin
 if nullif(line->>'offer_id','') is null then
 select * into p from public.products where category=line->>'category' and name=line->>'name' and (nullif(line->>'product_id','') is null or id=line->>'product_id') limit 1;
 if not found then return null;end if;return round(public.swift_product_checkout_price(p,coalesce(line->'selected_options','{}'))*100)::bigint;
 end if;
 select * into o from public.swift_store_offers where id=(line->>'offer_id')::uuid and category=line->>'category' and published and starts_at<=now() and (ends_at is null or ends_at>now());
 if not found then return null;end if;
 if nullif(line->>'offer_option_id','') is not null then
 select value into v from jsonb_array_elements(o.order_config->'options') where value->>'id'=line->>'offer_option_id';if v is null then return null;end if;
 total:=public.swift_discount_item_cents(o.category,null,o.id,(v->>'price_cents')::integer);
 else
 select value into g from jsonb_array_elements(o.order_config->'groups') where value->>'id'=line->>'offer_extra_group_id';
 select value into v from jsonb_array_elements(g->'choices') where value->>'id'=line->>'offer_extra_choice_id';if v is null then return null;end if;total:=(v->>'price_cents')::bigint;
 end if;
 if line->>'offer_quantity_mode' is distinct from 'individual' then
 for c in select value from jsonb_array_elements(coalesce(line->'offer_choices','[]')) loop
 select value into g from jsonb_array_elements(o.order_config->'groups') where value->>'id'=c->>'group_id';
 select value into v from jsonb_array_elements(g->'choices') where value->>'id'=c->>'choice_id';if v is null then return null;end if;total:=total+(v->>'price_cents')::bigint;
 end loop;
 end if;return total;
end; $$;
revoke all on function public.swift_checkout_line_cents(jsonb) from public,anon,authenticated;
CREATE OR REPLACE FUNCTION public.swiftpay_tracking_invoice()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$

declare line jsonb;item_sum numeric=0;qty integer;price numeric;delivery numeric=3.50;drink_count integer=0;only_brew boolean=true;invoice numeric;tip numeric;

begin

 if tg_op='INSERT' then

  if new.snapshot->>'payment' is distinct from 'SwiftPay' then return new;end if;

  if new.snapshot->>'courier_service'='true' then
   delivery:=(public.swift_courier_package_quote(new.snapshot->'courier_pickup',new.snapshot->'courier_dropoff',new.snapshot->>'service_zone',new.snapshot->'courier_request'->'package')->>'fee_cents')::numeric/100;
   if (new.snapshot->>'total')::numeric is distinct from delivery or jsonb_array_length(new.snapshot->'items')<>0 then raise exception 'Invalid courier total';end if;
   perform public.swiftpay_reserve('delivery',new.id,new.customer_id,round(delivery*100)::bigint,null);
   new.snapshot:=new.snapshot||jsonb_build_object('swiftpay_fee',0.25);return new;
  end if;
  if new.snapshot->>'pickup_service'='true' then

   if new.snapshot->>'store_paid' is distinct from 'true' or jsonb_array_length(new.snapshot->'items')<>0 then raise exception 'SwiftPay pickup covers the service fee for already-paid store items';end if;

   new.snapshot=new.snapshot||jsonb_build_object('total',null,'swiftpay_fee',0.25);

   return new;

  end if;

  if jsonb_array_length(new.snapshot->'items')=0 or coalesce(new.snapshot->>'taco_note','')<>'' then

   new.snapshot=new.snapshot||jsonb_build_object('needs_invoice',true,'total',null,'swiftpay_fee',0.25);return new;

  end if;

  for line in select value from jsonb_array_elements(new.snapshot->'items') loop

   qty=(line->>'quantity')::integer;price=(line->>'price')::numeric;

   if qty is null or qty not between 1 and 100 or price is null or price<0 or price<>round(price,2) then raise exception 'Invalid item quantity or price';end if;

   if public.swift_checkout_line_cents(line) is distinct from round(price*100)::bigint then

    new.snapshot=new.snapshot||jsonb_build_object('needs_invoice',true,'total',null,'swiftpay_fee',0.25);return new;

   end if;

   item_sum=item_sum+qty*price;drink_count=drink_count+qty;

   only_brew=only_brew and lower(trim(coalesce(line->>'category','')))='brew';

  end loop;

  

  tip=coalesce((new.snapshot->>'tip')::numeric,0);

  if tip<0 or tip>1000 or tip<>round(tip,2) then raise exception 'Invalid runner tip';end if;

  delivery:=(public.swift_region_quote(new.snapshot->'items',new.snapshot->>'customer_location')->>'fee_cents')::numeric/100;invoice=item_sum+delivery+tip;

  if (new.snapshot->>'total')::numeric is distinct from invoice then raise exception 'Order total changed. Refresh your checkout';end if;

  perform public.swiftpay_reserve('delivery',new.id,new.customer_id,round(invoice*100)::bigint,null);

  new.snapshot=new.snapshot||jsonb_build_object('swiftpay_fee',0.25);

 elsif new.snapshot is distinct from old.snapshot and exists(select 1 from public.swiftpay_payments where kind='delivery' and reference_id=new.id) then

  if new.snapshot->'total' is distinct from old.snapshot->'total' or new.snapshot->'payment' is distinct from old.snapshot->'payment' or new.snapshot->'items' is distinct from old.snapshot->'items' then raise exception 'A reserved SwiftPay invoice cannot be changed';end if;

 end if;

 if tg_op='UPDATE' then

  if new.phase in ('accepted','preparing','finding_runner') and public.swift_worker_kind() = 'admin' then

   update public.swiftpay_payments set approved_by=auth.uid() where kind='delivery' and reference_id=new.id and state='reserved' and approved_by is null;

  end if;

  if new.phase in ('cancelled','canceled','expired') then update public.swiftpay_payments set state='released',released_at=now() where kind='delivery' and reference_id=new.id and state in ('quoted','reserved');end if;

  if new.linked_order_id is not null and old.linked_order_id is null and new.snapshot->>'payment'='SwiftPay' and not exists(select 1 from public.swiftpay_payments where kind='delivery' and reference_id=new.id and state='reserved') then raise exception 'Wait for the customer to accept the SwiftPay invoice before dispatch';end if;

 end if;

 return new;

end; $function$
;
CREATE OR REPLACE FUNCTION public.swift_dispatch_run(p_request_id uuid, p_customer_name text, p_phone text, p_brief text, p_location text, p_payment_method text, p_kind text, p_tip numeric, p_stops jsonb, p_details jsonb DEFAULT '{}'::jsonb)
 RETURNS orders
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare r public.orders;base numeric;n integer;stop jsonb;details jsonb;target_zone text;zone_fee numeric;gift_snapshot jsonb;gift_pin text;
begin
 if public.swift_worker_kind() is distinct from 'admin' then raise exception 'Administrator access required' using errcode='42501';end if;
 if p_request_id is null then raise exception 'Dispatch request ID required';end if;
 if length(trim(coalesce(p_brief,''))) not between 1 and 15000 or strpos(p_brief,'[SWIFTSHOP_DETAILS]')>0 then raise exception 'Enter a valid run brief';end if;
 perform pg_advisory_xact_lock(hashtext('dispatch:'||p_request_id));
 select * into r from public.orders where dispatch_request_id=p_request_id;
 if found then return r;end if;
 if p_kind is null or p_kind not in('pickup_dropoff','shopping_list','multiple_pickups') or p_tip is null or p_tip<0 or p_tip>1000 or p_tip<>round(p_tip,2) then raise exception 'Invalid run type or SwiftShop tip';end if;
 if jsonb_typeof(p_stops) is distinct from 'array' then raise exception 'Add pickup and drop-off stops';end if;
 n:=jsonb_array_length(p_stops);
 if n<2 or n>8 or (p_kind<>'multiple_pickups' and n<>2) or (p_kind='multiple_pickups' and n<3) then raise exception 'Add the required pickups and one final drop-off';end if;
 for stop in select value from jsonb_array_elements(p_stops) loop
  if jsonb_typeof(stop->'location') is distinct from 'string' or length(trim(stop->>'location')) not between 3 and 500 or length(trim(coalesce(stop->>'label',''))) not between 1 and 150 then raise exception 'Each stop needs a name and address or coordinates';end if;
 end loop;
 base:=case p_kind when 'shopping_list' then 5 when 'multiple_pickups' then 6 else 3.5 end;
 if nullif(p_details->>'customer_tracking_id','') is not null then select zone_id,coalesce((snapshot->'delivery_pricing'->>'normal_fee_cents')::numeric/100,(snapshot->>'delivery_fee')::numeric) into target_zone,zone_fee from public.customer_order_tracking where id=(p_details->>'customer_tracking_id')::uuid;end if;
 target_zone:=coalesce(target_zone,nullif(p_details->>'service_zone',''),'orange-walk');
 if nullif(p_details->>'customer_tracking_id','') is not null then
  select snapshot into gift_snapshot from public.customer_order_tracking where id=(p_details->>'customer_tracking_id')::uuid;
  if jsonb_typeof(gift_snapshot->'gift')='object' then
   gift_pin:=gift_snapshot->>'customer_location';
   if coalesce(gift_pin,'')!~'^-?[0-9]+([.][0-9]+)?[ ]*,[ ]*-?[0-9]+([.][0-9]+)?$' then raise exception 'Gift recipient pin is missing. Confirm the saved delivery location before dispatch.';end if;
   p_stops:=jsonb_set(p_stops,array[(n-1)::text,'location'],to_jsonb(gift_pin));
   if strpos(p_location,'destination=')>0 then
    p_location:=regexp_replace(p_location,'([?&]destination=)[^&]*',E'\\1'||replace(gift_pin,',','%2C'));
   else p_location:=gift_pin;end if;
   p_details:=p_details||jsonb_build_object('gift',gift_snapshot->'gift','sender_name',gift_snapshot->>'sender_name','dropoff_location',gift_pin);
  end if;
 end if;
 if zone_fee is null then zone_fee:=public.swift_region_dispatch_quote(target_zone,p_stops);end if;
 if zone_fee is not null then base:=zone_fee;end if;

 details:=p_details||jsonb_build_object('route_type','delivery','pickup_location',p_stops->0->>'location','dropoff_location',p_location);
 perform set_config('swiftshop.dispatch_v2',jsonb_build_object('delivery_fee',base,'zone_id',target_zone,'kind',p_kind,'tip_cents',round(p_tip*100),'stops',p_stops,'request_id',p_request_id)::text,true);
 r:=public.dispatch_run(p_customer_name,p_phone,p_brief||E'\n[SWIFTSHOP_DETAILS]'||details::text,p_location,base+p_tip,'Standard',p_payment_method);
 perform set_config('swiftshop.dispatch_v2','',true);
 insert into public.run_events(order_reference,actor_id,event_type,detail) values(r.order_id,auth.uid(),'route_configured',jsonb_build_object('kind',p_kind,'customer_delivery_fee',base,'swift_tip',p_tip,'stops',n));
 return r;
end; $function$
;
CREATE OR REPLACE FUNCTION public.swift_dispatch_fee_preview(p_zone text, p_stops jsonb, p_tracking uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare fee numeric;t public.customer_order_tracking;
begin
 if not public.swift_region_admin() then raise exception 'Administrator access required' using errcode='42501';end if;
 if p_tracking is not null then
  select * into t from public.customer_order_tracking where id=p_tracking;
  if not found or t.zone_id is distinct from p_zone then raise exception 'Choose the customer order district';end if;
  fee:=coalesce((t.snapshot->'delivery_pricing'->>'normal_fee_cents')::numeric/100,nullif(t.snapshot->>'delivery_fee','')::numeric);
  if fee is not null and fee>=0 then return jsonb_build_object('fee_cents',round(fee*100),'checkout_locked',true,'breakdown',t.snapshot->'delivery_pricing');end if;
 end if;
 fee:=public.swift_region_dispatch_quote(p_zone,p_stops);
 return jsonb_build_object('fee_cents',round(fee*100),'checkout_locked',false);
end; $function$
;
CREATE OR REPLACE FUNCTION public.swift_region_dispatch_quote(p_zone text, p_stops jsonb)
 RETURNS numeric
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare r public.swift_delivery_fee_settings;result numeric;pickups jsonb:='[]';s jsonb;loc text;i integer;
begin
 result:=public.swift_region_dispatch_quote_before_stop_pricing(p_zone,p_stops);
 select * into r from public.swift_delivery_fee_settings where zone_id=p_zone;
 if r.custom_enabled then return (r.base_cents+greatest(jsonb_array_length(p_stops)-2,0)*r.stop_cents)::numeric/100;end if;
 if p_zone<>'orange-walk' then return result;end if;
 if jsonb_typeof(p_stops) is distinct from 'array' or jsonb_array_length(p_stops) not between 2 and 8 then raise exception 'Add pickups and a final drop-off';end if;
 for i in 0..jsonb_array_length(p_stops)-2 loop
  s:=p_stops->i;loc:=replace(s->>'location',' ','');
  if loc ~ '^-?[0-9]+(\.[0-9]+)?,-?[0-9]+(\.[0-9]+)?$' then
   pickups:=pickups||jsonb_build_array(jsonb_build_object('key',loc,'lat',split_part(loc,',',1)::double precision,'lng',split_part(loc,',',2)::double precision));
  elsif jsonb_array_length(p_stops)=2 then pickups:=jsonb_build_array(jsonb_build_object('key',loc));
  else raise exception 'Use exact map pins for every pickup to calculate extra-stop fees';end if;
 end loop;
 return (public.swift_pickup_stop_price(pickups)->>'fee_cents')::numeric/100;
end; $function$
;
CREATE OR REPLACE FUNCTION public.swift_admin_store_delivery_fees(p_zone text, p_data jsonb DEFAULT NULL::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
 return jsonb_build_object('stores',result,'multi_store_fee_cents',null,'zone_id',z);
end; $function$
;
