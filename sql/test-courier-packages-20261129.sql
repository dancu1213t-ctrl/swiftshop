begin;
do $$ declare c jsonb:=swift_pricing_private.package_config('orange-walk');q jsonb;m numeric;
begin
c:=c||'{"light_cents":375,"standard_cents":500,"heavy_cents":650,"threshold_miles":1.7,"addon_cents":150}'::jsonb;
foreach m in array array[0.1,1.7,1.70001,5]::numeric[] loop
q:=swift_pricing_private.package_price('{"count":1,"weight_kg":1,"bulky":false}',m,c);
if (q->>'fee_cents')::int<>(375+case when m>1.7 then 150 else 0 end) then raise exception 'Light threshold failed';end if;
end loop;
q:=swift_pricing_private.package_price('{"count":2,"weight_kg":5,"bulky":false}',2,c);if (q->>'fee_cents')::int<>650 then raise exception 'Standard failed';end if;
q:=swift_pricing_private.package_price('{"count":3,"weight_kg":5,"bulky":false}',2,c);if (q->>'fee_cents')::int<>800 then raise exception 'Heavy failed';end if;
q:=swift_pricing_private.package_price('{"count":1,"weight_kg":1,"bulky":true}',.5,c);if q->>'tier'<>'heavy' then raise exception 'Bulk failed';end if;
q:=swift_pricing_private.package_price('{"count":1,"weight_kg":1,"bulky":false}',2,c||'{"addon_cents":200}');if (q->>'fee_cents')::int<>575 then raise exception 'Configurable add-on failed';end if;
begin perform swift_pricing_private.package_price('{"count":0,"weight_kg":1,"bulky":false}',1,c);raise exception 'Invalid count accepted' using errcode='23514';exception when raise_exception then null;end;
begin perform public.swift_admin_courier_packages('orange-walk',null);raise exception 'Unauthorized admin accepted' using errcode='23514';exception when raise_exception or insufficient_privilege then null;end;
end $$;rollback;select 'PASS package tiers, boundary, configuration, invalid declarations and admin access' result;
