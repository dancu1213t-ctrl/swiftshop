begin;
select set_config('request.jwt.claims',jsonb_build_object('sub',(select user_id from public.swift_admin_portal_members where portal_role='owner' and active limit 1),'role','authenticated')::text,true);
create temporary table closure_request_test(id uuid,zone_id text);
create trigger closure_test before insert on closure_request_test for each row execute function public.swift_app_request_guard();
do $$
declare r jsonb;blocked boolean:=false;
begin
 perform public.swift_admin_app_status(null,true,'We will be back soon.');
 perform public.swift_admin_app_status('orange-walk',true,'Test');
 if not(public.swift_app_status('orange-walk')->>'is_open')::boolean then raise exception 'Open failed';end if;
 perform public.swift_admin_app_status('orange-walk',false,'Back tomorrow');
 r:=public.swift_app_status('orange-walk');
 if (r->>'is_open')::boolean or r->>'message'<>'Back tomorrow' then raise exception 'Area close failed';end if;
 if not(public.swift_app_status('belize-city')->>'is_open')::boolean then raise exception 'Other area affected';end if;
 begin insert into closure_request_test values(gen_random_uuid(),'orange-walk');exception when raise_exception then blocked:=true;end;
 if not blocked then raise exception 'Closed request not blocked';end if;
 perform public.swift_admin_app_status('orange-walk',true,'Open');
 insert into closure_request_test values(gen_random_uuid(),'orange-walk');
 perform public.swift_admin_app_status(null,false,'Global closure');
 if (public.swift_app_status('belize-city')->>'is_open')::boolean then raise exception 'Global closure failed';end if;
 if public.swift_app_status('orange-walk')->>'message'<>'Global closure' then raise exception 'Global message priority failed';end if;
 perform public.swift_admin_app_status(null,true,'Open');
 if not(public.swift_app_status('orange-walk')->>'is_open')::boolean then raise exception 'Reopen failed';end if;
 perform set_config('request.jwt.claims','{}',true);blocked:=false;
 begin perform public.swift_admin_app_status(null,false,'Unauthorized');exception when insufficient_privilege then blocked:=true;end;
 if not blocked then raise exception 'Unauthorized control accepted';end if;
end $$;
select 'PASS: default/open, area isolation, message, request blocking, reopen, global priority, unauthorized control; all state changes rolled back' result;
rollback;