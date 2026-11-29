begin;do $$declare owner_id uuid;q uuid:=gen_random_uuid();driver uuid;d jsonb;
begin
 select id into owner_id from auth.users where email='dancu1213t@gmail.com';perform set_config('request.jwt.claim.sub',owner_id::text,true);
 perform public.swift_admin_service_fees('orange-walk','courier','{"enabled":true,"low_cents":300,"mid_cents":450,"high_cents":650,"first_miles":1.3,"second_miles":1.5}');
 d:=public.swift_courier_quote('{"lat":18.08,"lng":-88.56}','{"lat":18.081,"lng":-88.56}','orange-walk');
 if (d->>'fee_cents')::int<>300 then raise exception 'Courier custom fee mismatch: %',d;end if;
 perform public.swift_admin_service_fees('orange-walk','courier','{"enabled":false,"low_cents":300,"mid_cents":450,"high_cents":650,"first_miles":1.3,"second_miles":1.5}');
 d:=public.swift_courier_quote('{"lat":18.08,"lng":-88.56}','{"lat":18.081,"lng":-88.56}','orange-walk');if (d->>'fee_cents')::int<>500 then raise exception 'Courier default restore mismatch';end if;
 perform public.swift_admin_service_fees('orange-walk','ride','{"enabled":true,"base_cents":600,"included_miles":1,"step_miles":0.5,"step_cents":100,"return_cents":75}');
 select driver_id into driver from public.swiftride_pricing_quotes where driver_id is not null limit 1;
 insert into public.swiftride_pricing_quotes(id,customer_id,driver_id,booking,road_miles,pickup_miles,standard_fare,pickup_supplement,return_miles,return_allowance,rounding_adjustment,requires_confirmation,expires_at) values(q,owner_id,driver,'{"p_pickup_lat":18.08,"p_pickup_lng":-88.56}',2.1,.1,5,0,2,0,0,false,now()+interval '5 minutes');
 select to_jsonb(x) into d from public.swiftride_pricing_quotes x where id=q;
 if (d->>'standard_fare')::numeric<>9 or (d->>'return_allowance')::numeric<>1.5 then raise exception 'Ride 6+3 steps / return mismatch: %',d;end if;
 perform public.swift_admin_service_fees('orange-walk','ride','{"enabled":false,"base_cents":600,"included_miles":1,"step_miles":0.5,"step_cents":100,"return_cents":75}');
 if (select expires_at>now() from public.swiftride_pricing_quotes where id=q) then raise exception 'Old unbooked quote not expired';end if;
 begin perform public.swift_admin_service_fees('orange-walk','ride','{"enabled":true,"base_cents":600,"included_miles":1,"step_miles":0,"step_cents":100,"return_cents":75}');raise exception 'Zero step allowed';exception when others then if sqlerrm='Zero step allowed' then raise;end if;end;
 perform set_config('request.jwt.claim.sub','',true);begin perform public.swift_admin_service_fees('orange-walk','ride');raise exception 'Unauthorized access';exception when others then if sqlerrm='Unauthorized access' then raise;end if;end;
end $$;rollback;select 'PASS: courier override/default restore, BZ$9 ride + BZ$1.50 return, expired unbooked quotes, validation and unauthorized rejection; all changes rolled back' result;