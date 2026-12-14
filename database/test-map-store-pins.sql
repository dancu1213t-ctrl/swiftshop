-- Run inside BEGIN / ROLLBACK. Never leaves a real store moved.
do $test$
declare actor uuid; before_row jsonb; after_row jsonb; old_lat double precision; old_lng double precision;
 request_id uuid:=gen_random_uuid(); result jsonb; revision_before bigint; customer_meta jsonb; worker_meta jsonb;
begin
 select id into actor from public.profiles where role='admin' and active limit 1;
 if actor is null then raise exception 'Admin fixture missing';end if;
 perform set_config('request.jwt.claim.sub',actor::text,true);
 perform set_config('request.jwt.claims',jsonb_build_object('sub',actor,'role','authenticated')::text,true);
 select to_jsonb(m),m.latitude,m.longitude into before_row,old_lat,old_lng from public.merchant_storefronts m where m.category='Brew';
 if before_row is null then raise exception 'Brew fixture missing';end if;
 if not exists(select 1 from jsonb_array_elements(public.swift_map_store_pins()) s where s->>'category'='Brew') then raise exception 'Store list missing Brew';end if;
 select revision into revision_before from swift_map_private.store_pin_revision where singleton;
 result:=public.swift_map_store_pin_save('Brew',old_lat+0.00001,old_lng+0.00001,old_lat,old_lng,request_id);
 select to_jsonb(m) into after_row from public.merchant_storefronts m where m.category='Brew';
 if before_row-'latitude'-'longitude' <> after_row-'latitude'-'longitude' then raise exception 'Non-coordinate store fields changed';end if;
 if (select revision from swift_map_private.store_pin_revision where singleton)<>revision_before+1 then raise exception 'Store revision not bumped';end if;
 if public.swift_map_store_pin_save('Brew',old_lat+0.00001,old_lng+0.00001,old_lat,old_lng,request_id)<>result then raise exception 'Retry is not idempotent';end if;
 begin
  perform public.swift_map_store_pin_save('Brew',old_lat+0.00002,old_lng,old_lat,old_lng,gen_random_uuid());
  raise exception 'Stale save incorrectly allowed';
 exception when serialization_failure then null;end;
 begin
  perform public.swift_map_store_pin_save('Brew',91,old_lng,old_lat,old_lng,gen_random_uuid());
  raise exception 'Invalid coordinates allowed';
 exception when raise_exception then if SQLERRM='Invalid coordinates allowed' then raise;end if;end;
 worker_meta:=public.swift_map_features(null,false);
 customer_meta:=public.swift_customer_map_features(null);
 if (worker_meta->>'store_revision')::bigint<>revision_before+1 or worker_meta->'store_revision'<>customer_meta->'store_revision' then raise exception 'Metadata revision not shared';end if;
 if public.swift_customer_map_features((customer_meta->>'revision')::bigint)->'store_revision'<>customer_meta->'store_revision' then raise exception 'Unchanged response loses store revision';end if;
 if not exists(select 1 from jsonb_array_elements(public.swift_region_catalogue_fast()->'stores') s where s->>'category'='Brew' and (s->>'latitude')::float8=old_lat+0.00001) then raise exception 'Public catalogue pin did not update';end if;
 perform set_config('request.jwt.claim.sub','',true);perform set_config('request.jwt.claims','{}',true);
 begin perform public.swift_map_store_pins();raise exception 'Anonymous store editor access allowed';
 exception when insufficient_privilege then null;end;
 if has_function_privilege('anon','public.swift_map_store_pin_save(text,double precision,double precision,double precision,double precision,uuid)','EXECUTE')
 or has_function_privilege('anon','public.swift_map_store_pins()','EXECUTE')
 then raise exception 'Anonymous editing RPC grant';end if;
 if has_table_privilege('authenticated','swift_map_private.store_pin_revision','SELECT') then raise exception 'Direct private table access';end if;
end $test$;
select 'PASS: admin save, metadata/contact preservation, idempotent retry, stale protection, bounds, shared catalogue and public cache revision, anonymous denial' as result;
