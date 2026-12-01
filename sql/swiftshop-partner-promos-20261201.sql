
alter table public.swift_store_offers add column swift_promo boolean not null default false;
create function public.swift_offer_promo_guard() returns trigger language plpgsql security definer set search_path='' as $$
declare z text;partner_name text;partner_lat double precision;partner_lng double precision;
begin
 if tg_op in ('UPDATE','DELETE') and old.swift_promo then
  select zone_id into z from public.swift_store_registry where category=old.category;
  if z is null then raise exception 'A SwiftShop promo must belong to a registered partner store';end if;
  perform public.swift_admin_effective_zone(z);
 end if;
 if tg_op<>'DELETE' and new.swift_promo then
  select s.zone_id,s.name,m.latitude,m.longitude into z,partner_name,partner_lat,partner_lng from public.swift_store_registry s left join public.merchant_storefronts m using(category) where s.category=new.category;
  if z is null or new.is_general or new.category=any(array['Snack','Drink','Household','Hygiene','Vegetables','Treats']) then raise exception 'Choose a partner store for this SwiftShop promo';end if;
  perform public.swift_admin_effective_zone(z);
  if new.pickup_lat is null or new.pickup_lng is null then new.pickup_lat:=partner_lat;new.pickup_lng:=partner_lng;end if;
  if coalesce(trim(new.pickup_name),'')='' then new.pickup_name:=partner_name;end if;
  if new.published and (new.pickup_lat is null or new.pickup_lng is null) then raise exception 'Set the partner store pickup pin before publishing this promo';end if;
  if coalesce((new.order_config->>'enabled')::boolean,false) is not true or jsonb_array_length(coalesce(new.order_config->'options','[]'::jsonb))<1 then raise exception 'Enable ordering and add a priced bundle option before featuring this promo';end if;
 end if;
 if tg_op='DELETE' then return old;end if;return new;
end $$;
revoke all on function public.swift_offer_promo_guard() from public,anon,authenticated;
create trigger swift_offer_promo_guard before insert or update or delete on public.swift_store_offers for each row execute function public.swift_offer_promo_guard();
