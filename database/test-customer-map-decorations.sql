-- Run inside BEGIN / ROLLBACK.
do $$
declare data jsonb; h text:='customer-map-rollback-icon'; f uuid:=gen_random_uuid(); rev bigint;
begin
 select coalesce(max(revision),0)+1 into rev from swift_map_private.features;
 insert into swift_map_private.icons(hash,png) values(h,'data:image/png;base64,AAAA');
 insert into swift_map_private.features(id,data,active,revision,updated_by) values(f,jsonb_build_object('kind','place','label','Rollback-only hidden marker','geometry',jsonb_build_object('type','Point','coordinates',jsonb_build_array(-88.56,18.08)),'icon_hash',h),false,rev,gen_random_uuid());
 if public.swift_customer_map_icons(array[h]) ? h then raise exception 'Hidden icon leaked';end if;
 data:=public.swift_customer_map_features();
 if exists(select 1 from jsonb_array_elements(data->'features') x where x->>'id'=f::text) then raise exception 'Removed marker leaked';end if;
 if exists(select 1 from jsonb_array_elements(data->'features') x where x ? 'updated_by' or x ? 'created_by' or x ? 'version') then raise exception 'Internal metadata leaked';end if;
 if public.swift_customer_map_features((data->>'revision')::bigint)->>'unchanged'<>'true' then raise exception 'Revision cache failed';end if;
 update swift_map_private.features set active=true,revision=rev+1 where id=f;
 if not (public.swift_customer_map_icons(array[h]) ? h) then raise exception 'Published icon unavailable';end if;
 if not exists(select 1 from jsonb_array_elements(public.swift_customer_map_features()->'features') x where x->>'id'=f::text) then raise exception 'Published marker unavailable';end if;
 if has_function_privilege('anon','public.swift_map_save(uuid,integer,jsonb,uuid,text)','execute') then raise exception 'Customer can save markers';end if;
 if has_schema_privilege('anon','swift_map_private','usage') then raise exception 'Private schema exposed';end if;
end $$;
set local role anon;
select jsonb_array_length(public.swift_customer_map_features()->'features')>=4 as anonymous_read_works;
do $$begin
 begin perform 1 from swift_map_private.features; raise exception 'Direct table read allowed';exception when insufficient_privilege then null;end;
end $$;
reset role;
select 'PASS public active markers/icons, removed exclusion, private metadata, cached revision and no write access' result;