create or replace function swift_pricing_private.package_price(p jsonb,miles numeric,c jsonb) returns jsonb language plpgsql immutable set search_path='' as $$
declare count_n numeric;weight_n numeric;t text;base integer;extra integer;handling text;
begin
if p is null or p='null'::jsonb then t:='standard';
else
if jsonb_typeof(p->'count') is distinct from 'number' or jsonb_typeof(p->'bulky') is distinct from 'boolean' then raise exception 'Declare package count and bulk size';end if;
count_n:=(p->>'count')::numeric;
if count_n<>trunc(count_n) or count_n not between 1 and 50 then raise exception 'Use a valid package count';end if;
if p ? 'handling' then
handling:=p->>'handling';
if handling is null or handling not in('fragile','non_fragile','includes_drinks') then raise exception 'Choose Fragile, Non-Fragile or Includes Drinks';end if;
t:=case when (p->>'bulky')::boolean or count_n>(c->>'standard_bags')::numeric then 'heavy' when count_n=1 and handling='non_fragile' then 'light' else 'standard' end;
else
-- Compatibility for bookings from the previous client.
if jsonb_typeof(p->'weight_kg') is distinct from 'number' then raise exception 'Choose a package type';end if;
weight_n:=(p->>'weight_kg')::numeric;
if weight_n<=0 or weight_n>(c->>'max_kg')::numeric then raise exception 'Package exceeds courier limits';end if;
t:=case when (p->>'bulky')::boolean or count_n>(c->>'standard_bags')::numeric or weight_n>(c->>'standard_kg')::numeric then 'heavy' when count_n=1 and weight_n<=(c->>'light_kg')::numeric then 'light' else 'standard' end;
end if;
end if;
base:=(c->>(t||'_cents'))::integer;extra:=case when miles>(c->>'threshold_miles')::numeric then (c->>'addon_cents')::integer else 0 end;
return jsonb_build_object('tier',t,'base_cents',base,'long_distance_cents',extra,'threshold_miles',c->'threshold_miles','fee_cents',base+extra,'pricing_mode','package','rules',c);
end $$;
