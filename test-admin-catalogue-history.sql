begin;do $$declare owner_id uuid;p jsonb;r jsonb;before_orders int;before_rides int;before_products int;before_payments int;photo text;row_id text;
begin
 select id into owner_id from auth.users where email='dancu1213t@gmail.com';perform set_config('request.jwt.claim.sub',owner_id::text,true);
 foreach row_id in array array['Snack','Drink','Household','Hygiene','Vegetables','Treats'] loop perform public.swift_admin_check_store(row_id);end loop;
 r:=public.swift_admin_catalogue('orange-walk','Snack','',0);if jsonb_array_length(r->'items')<>25 or not (r->>'more')::boolean then raise exception 'Snack pagination failed';end if;
 select value->>'id' into row_id from jsonb_array_elements(r->'items') limit 1;photo:=public.swift_admin_product_image(row_id);if photo is null then raise exception 'Product image unavailable';end if;
 r:=public.swift_admin_catalogue('orange-walk','Snack','',25);if jsonb_array_length(r->'items')<1 then raise exception 'Remaining Snack products missing';end if;
 select count(*) into before_orders from public.customer_order_tracking;select count(*) into before_rides from public.swiftride_orders;select count(*) into before_products from public.products;select count(*) into before_payments from public.swift_worker_payments;
 p:=public.swift_admin_area_history_reset('orange-walk');
 begin perform public.swift_admin_area_history_reset('orange-walk',(p->>'before')::timestamptz,'WRONG');raise exception 'Wrong confirmation accepted';exception when others then if sqlerrm='Wrong confirmation accepted' then raise;end if;end;
 perform public.swift_admin_area_history_reset('orange-walk',(p->>'before')::timestamptz,p->>'confirmation');
 if exists(select 1 from jsonb_array_elements(public.swift_admin_portal_snapshot('orange-walk')->'orders') x where x->>'phase' in('delivered','cancelled') and (x->>'updated_at')::timestamptz<=(p->>'before')::timestamptz) then raise exception 'Archived order still in operational view';end if;
 if exists(select 1 from jsonb_array_elements(public.swift_admin_portal_rides('orange-walk')) x where x->>'status' in('completed','cancelled')) then raise exception 'Archived ride still in operational view';end if;
 if before_orders<>(select count(*) from public.customer_order_tracking) or before_rides<>(select count(*) from public.swiftride_orders) or before_products<>(select count(*) from public.products) or before_payments<>(select count(*) from public.swift_worker_payments) then raise exception 'Protected records removed';end if;
 begin perform public.swift_admin_area_history_reset(null);raise exception 'All-area reset allowed';exception when others then if sqlerrm='All-area reset allowed' then raise;end if;end;
 perform set_config('request.jwt.claim.sub','',true);begin perform public.swift_admin_area_history_reset('orange-walk');raise exception 'Unauthorized reset allowed';exception when others then if sqlerrm='Unauthorized reset allowed' then raise;end if;end;
end $$;rollback;select 'PASS: platform catalogue pages/photos, typed confirmation, area-only archive, clean operational views and preserved original/financial records. All reset test changes rolled back.' result;