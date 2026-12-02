alter table public.swift_store_offers add column delivery_fee_cents integer;
alter table public.swift_store_offers add constraint swift_offer_delivery_fee_check check (delivery_fee_cents is null or (swift_promo and delivery_fee_cents between 0 and 100000));
CREATE OR REPLACE FUNCTION public.swift_region_quote_base_delivery(p_items jsonb, p_coordinates text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
end $function$;

revoke all on function public.swift_region_quote_base_delivery(jsonb,text) from public,anon,authenticated;
create or replace function public.swift_region_quote(p_items jsonb,p_coordinates text)
returns jsonb language plpgsql stable security definer set search_path='' as $$
declare q jsonb;promo_fee integer;promo_id uuid;promo_end timestamptz;promo_updated timestamptz;baseline integer;
begin
 q:=public.swift_region_quote_base_delivery(p_items,p_coordinates);
 if (q->>'store_count')::int<>1 then return q;end if;
 select o.delivery_fee_cents,o.id,o.ends_at,o.updated_at into promo_fee,promo_id,promo_end,promo_updated
 from public.swift_store_offers o
 where o.swift_promo and o.delivery_fee_cents is not null and o.published
 and o.starts_at<=now() and (o.ends_at is null or o.ends_at>now())
 and coalesce((o.order_config->>'enabled')::boolean,false)
 and exists(select 1 from jsonb_array_elements(p_items)i where i->>'offer_id'=o.id::text and i->>'category'=o.category and coalesce((i->>'quantity')::numeric,1)>0)
 order by o.delivery_fee_cents,o.id limit 1;
 if promo_fee is null or promo_fee>=(q->>'fee_cents')::int then return q;end if;
 baseline:=coalesce((q->>'normal_fee_cents')::int,(q->>'fee_cents')::int);
 return q||jsonb_build_object('fee_cents',promo_fee,'base_fee_cents',promo_fee,'extra_stop_fee_cents',0,
 'normal_fee_cents',baseline,'savings_cents',greatest(0,baseline-promo_fee),'offer_active',true,
 'promo_delivery_active',true,'delivery_offer_id',promo_id,'offer_ends_at',promo_end,
 'nearby_extra_stops',0,'cross_town_extra_stops',0,'pricing_kind','promo_delivery',
 'pricing_version','promo-fees-20261202','fee_settings_updated_at',promo_updated);
end $$;
revoke all on function public.swift_region_quote(jsonb,text) from public;
grant execute on function public.swift_region_quote(jsonb,text) to anon,authenticated;
