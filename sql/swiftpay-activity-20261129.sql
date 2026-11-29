-- Read-only history API. Does not accept an account id from the client.
create or replace function public.swiftpay_activity(p_before timestamptz default null,p_before_id uuid default null,p_limit integer default 25)
returns jsonb language plpgsql security definer set search_path='' as $$
declare result jsonb; items jsonb; last_item jsonb; amount integer:=least(100,greatest(1,coalesce(p_limit,25)));
begin
 if auth.uid() is null then raise exception 'Sign in to see your activity';end if;
 if (p_before is null)<>(p_before_id is null) then raise exception 'Invalid activity cursor';end if;
 select coalesce(jsonb_agg(to_jsonb(t) order by t.created_at desc,t.id desc),'[]'::jsonb) into result from
 (select id,kind,amount_cents,fee_cents,balance_after_cents,reason,reference_kind,reference_id,created_at from public.swiftpay_transactions
 where customer_id=auth.uid() and (p_before is null or (created_at,id)<(p_before,p_before_id))
 order by created_at desc,id desc limit amount+1) t;
 select coalesce(jsonb_agg(value order by ordinal),'[]'::jsonb) into items from jsonb_array_elements(result) with ordinality as e(value,ordinal) where ordinal<=amount;
 last_item:=items->(jsonb_array_length(items)-1);
 return jsonb_build_object('rows',items,'next',case when jsonb_array_length(result)>amount then jsonb_build_object('created_at',last_item->>'created_at','id',last_item->>'id') else null end);
end $$;
revoke all on function public.swiftpay_activity(timestamptz,uuid,integer) from public,anon;
grant execute on function public.swiftpay_activity(timestamptz,uuid,integer) to authenticated;
