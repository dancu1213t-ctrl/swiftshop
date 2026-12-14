-- Customer map decoration exposes active, published annotations only.
create function public.swift_customer_map_features(p_revision bigint default null) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare revision_value bigint; items jsonb;
begin
 select coalesce(max(revision),0) into revision_value from swift_map_private.features;
 if p_revision=revision_value then return jsonb_build_object('revision',revision_value,'unchanged',true);end if;
 select coalesce(jsonb_agg(jsonb_build_object('id',f.id,'active',true,'kind',f.data->'kind','label',f.data->'label','notes',f.data->'notes','geometry',f.data->'geometry','color',f.data->'color','size',f.data->'size','directions',f.data->'directions','icon_hash',f.data->'icon_hash') order by f.id),'[]') into items from swift_map_private.features f where f.active;
 return jsonb_build_object('revision',revision_value,'features',items);
end $$;
create function public.swift_customer_map_icons(p_hashes text[]) returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare items jsonb;
begin
 if coalesce(cardinality(p_hashes),0)>32 then raise exception 'Too many map icons requested';end if;
 select coalesce(jsonb_object_agg(i.hash,i.png),'{}') into items from swift_map_private.icons i where i.hash=any(p_hashes)
 and exists(select 1 from swift_map_private.features f where f.active and f.data->>'icon_hash'=i.hash);
 return items;
end $$;
revoke all on function public.swift_customer_map_features(bigint),public.swift_customer_map_icons(text[]) from public;
grant execute on function public.swift_customer_map_features(bigint),public.swift_customer_map_icons(text[]) to anon,authenticated;
notify pgrst,'reload schema';
