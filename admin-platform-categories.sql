create or replace function public.swift_admin_check_store(p_category text) returns void language plpgsql stable security definer set search_path='' as $$
declare z text;allowed text;
begin allowed:=public.swift_admin_effective_zone(null);
 if p_category=any(array['Snack','Drink','Household','Hygiene','Vegetables','Treats']) then z:='orange-walk';
 else select zone_id into z from public.swift_store_registry where category=p_category;if not found then raise exception 'Store not found';end if;end if;
 if allowed is not null and z is distinct from allowed then raise exception 'Store access is outside your assigned area' using errcode='42501';end if;
end $$;