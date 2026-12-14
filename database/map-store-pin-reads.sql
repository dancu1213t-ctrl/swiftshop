CREATE OR REPLACE FUNCTION public.swift_map_features(p_revision bigint DEFAULT NULL::bigint, p_admin boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare rev bigint; rows jsonb; store_rev bigint;
begin
 perform swift_map_private.authorize(p_admin);
 select revision into store_rev from swift_map_private.store_pin_revision where singleton;
 select coalesce(max(revision),0) into rev from swift_map_private.features;
 if p_revision=rev then return jsonb_build_object('store_revision',store_rev,'revision',rev,'unchanged',true); end if;
 select coalesce(jsonb_agg(swift_map_private.feature_json(f) order by f.updated_at desc),'[]') into rows
 from swift_map_private.features f where p_admin or active;
 return jsonb_build_object('store_revision',store_rev,'revision',rev,'features',rows);
end $function$
;
CREATE OR REPLACE FUNCTION public.swift_customer_map_features(p_revision bigint DEFAULT NULL::bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare revision_value bigint; items jsonb; store_rev bigint;
begin
 select revision into store_rev from swift_map_private.store_pin_revision where singleton;
 select coalesce(max(revision),0) into revision_value from swift_map_private.features;
 if p_revision=revision_value then return jsonb_build_object('store_revision',store_rev,'revision',revision_value,'unchanged',true);end if;
 select coalesce(jsonb_agg(jsonb_build_object('id',f.id,'active',true,'kind',f.data->'kind','label',f.data->'label','notes',f.data->'notes','geometry',f.data->'geometry','color',f.data->'color','size',f.data->'size','directions',f.data->'directions','icon_hash',f.data->'icon_hash') order by f.id),'[]') into items from swift_map_private.features f where f.active;
 return jsonb_build_object('store_revision',store_rev,'revision',revision_value,'features',items);
end $function$
;
