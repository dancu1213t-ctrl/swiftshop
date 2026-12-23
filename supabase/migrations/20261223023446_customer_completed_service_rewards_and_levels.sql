begin;
create schema if not exists swift_rewards_private;
revoke all on schema swift_rewards_private from public,anon,authenticated;
create table swift_rewards_private.catalog(
 id text primary key,points integer not null check(points>0),title text not null,description text not null,icon text not null
);
insert into swift_rewards_private.catalog values
 ('r2_100',100,'One free latte','One free latte from any store','☕'),
 ('r2_200',200,'Free meal + drink','One free meal plus a drink','🍽'),
 ('r2_300',300,'Meal for two','Meal for two · Sponsored by SwiftShop','🍽'),
 ('r2_400',400,'BZ$150 shopping goods','BZ$150 worth of shopping goods','🛍'),
 ('r2_700',700,'BZ$200 shopping goods','BZ$200 worth of shopping goods','🛍');
alter table swift_rewards_private.catalog enable row level security;

alter table public.swift_order_points_awards drop constraint swift_order_points_awards_points_check;
alter table public.swift_order_points_awards add constraint swift_order_points_awards_points_check check(points in (3,4));
alter table public.swift_order_points_awards alter column points set default 3;
create table public.swift_ride_points_awards(
 ride_id uuid primary key references public.swiftride_orders(id) on delete cascade,
 customer_id uuid not null references auth.users(id) on delete cascade,
 points integer not null default 5 check(points=5),awarded_at timestamptz not null default now()
);
alter table public.swift_ride_points_awards enable row level security;
revoke all on public.swift_ride_points_awards from public,anon,authenticated;
create index swift_ride_points_customer on public.swift_ride_points_awards(customer_id);

create or replace function public.swift_award_order_points() returns trigger
language plpgsql security definer set search_path='' as $$
declare awarded integer;amount integer;
begin
 if new.customer_id is null or new.phase<>'delivered' then return new;end if;
 if tg_op='UPDATE' then if old.phase='delivered' then return new;end if;end if;
 -- Existing placement awards remain intact and prevent a second award.
 if not exists(select 1 from public.swiftshop_users where auth_user_id=new.customer_id) then return new;end if;
 amount:=case when new.snapshot->'courier_service' is not null and new.snapshot->'courier_service'<>'null'::jsonb and new.snapshot->'courier_service'<>'false'::jsonb then 4 else 3 end;
 insert into public.swift_order_points_awards(order_id,customer_id,points) values(new.id,new.customer_id,amount) on conflict(order_id) do nothing;
 get diagnostics awarded=row_count;
 if awarded=1 then update public.swiftshop_users set points=coalesce(points,0)+amount where auth_user_id=new.customer_id;end if;
 return new;
end $$;
revoke all on function public.swift_award_order_points() from public,anon,authenticated;
drop trigger swift_order_points on public.customer_order_tracking;
create trigger swift_order_points after update of phase on public.customer_order_tracking for each row execute function public.swift_award_order_points();

create function swift_rewards_private.award_ride() returns trigger
language plpgsql security definer set search_path='' as $$
declare awarded integer;
begin
 if new.customer_id is null or new.status<>'completed' then return new;end if;
 if tg_op='UPDATE' then if old.status='completed' then return new;end if;end if;
 if not exists(select 1 from public.swiftshop_users where auth_user_id=new.customer_id) then return new;end if;
 insert into public.swift_ride_points_awards(ride_id,customer_id) values(new.id,new.customer_id) on conflict(ride_id) do nothing;
 get diagnostics awarded=row_count;
 if awarded=1 then update public.swiftshop_users set points=coalesce(points,0)+5 where auth_user_id=new.customer_id;end if;
 return new;
end $$;
revoke all on function swift_rewards_private.award_ride() from public,anon,authenticated;
create trigger swift_ride_points after update of status on public.swiftride_orders for each row execute function swift_rewards_private.award_ride();

alter table public.user_milestone_redemptions add column if not exists reward_title text;
alter table public.user_milestone_redemptions add column if not exists required_points integer;
create or replace function public.swift_customer_reward_allowed(p_phone text,p_milestone text) returns boolean
language sql stable security definer set search_path='' as $$
 select exists(select 1 from public.swiftshop_users u where u.auth_user_id=auth.uid() and u.phone=p_phone and (
 exists(select 1 from swift_rewards_private.catalog c where c.id=p_milestone and u.points>=c.points)
 or exists(select 1 from public.user_milestone_redemptions r where r.phone=u.phone and r.milestone_id=p_milestone and r.status='SAVED')
 ));
$$;

create function public.swift_customer_rewards_summary() returns jsonb
language plpgsql stable security definer set search_path='' as $$
declare uid uuid:=auth.uid();completed bigint;u public.swiftshop_users;catalog jsonb;
begin
 if not exists(select 1 from auth.users where id=uid and email_confirmed_at is not null and not coalesce(is_anonymous,false)) then raise exception 'Verified customer session required' using errcode='42501';end if;
 select * into u from public.swiftshop_users where auth_user_id=uid;
 if not found then raise exception 'Create your customer profile first';end if;
 select (select count(*) from public.customer_order_tracking where customer_id=uid and phase='delivered')+(select count(*) from public.swiftride_orders where customer_id=uid and status='completed') into completed;
 select jsonb_agg(to_jsonb(c) order by c.points) into catalog from swift_rewards_private.catalog c;
 return jsonb_build_object('points',coalesce(u.points,0),'completed',completed,'level',case when completed>=40 then 'Premium Shopper' when completed>=7 then 'Gold Shopper' else 'Bronze Shopper' end,'next_level_at',case when completed>=40 then null when completed>=7 then 40 else 7 end,'catalog',catalog,'earning',jsonb_build_object('delivery',3,'courier',4,'ride',5));
end $$;
revoke all on function public.swift_customer_rewards_summary() from public,anon;
grant execute on function public.swift_customer_rewards_summary() to authenticated;

create function public.swift_customer_reward_request(p_milestone text,p_save boolean default false) returns jsonb
language plpgsql security definer set search_path='' as $$
declare u public.swiftshop_users;c swift_rewards_private.catalog;existing public.user_milestone_redemptions;target text;
begin
 if not exists(select 1 from auth.users where id=auth.uid() and email_confirmed_at is not null and not coalesce(is_anonymous,false)) then raise exception 'Verified customer session required' using errcode='42501';end if;
 select * into u from public.swiftshop_users where auth_user_id=auth.uid() for update;
 if not found then raise exception 'Create your customer profile first';end if;
 select * into c from swift_rewards_private.catalog where id=p_milestone;
 select * into existing from public.user_milestone_redemptions where phone=u.phone and milestone_id=p_milestone for update;
 if existing.status in ('REQUESTED','REDEEMED') then return jsonb_build_object('status',existing.status,'already_requested',true);end if;
 if c.id is null then
  if existing.status is distinct from 'SAVED' then raise exception 'Reward unavailable';end if;
 else
  if coalesce(u.points,0)<c.points then raise exception 'More points needed to unlock this reward';end if;
 end if;
 target:=case when p_save then 'SAVED' else 'REQUESTED' end;
 insert into public.user_milestone_redemptions(phone,milestone_id,status,reward_title,required_points,updated_at)
 values(u.phone,p_milestone,target,coalesce(c.title,existing.reward_title),coalesce(c.points,existing.required_points),now())
 on conflict(phone,milestone_id) do update set status=excluded.status,reward_title=excluded.reward_title,required_points=excluded.required_points,updated_at=now();
 return jsonb_build_object('status',target,'already_requested',false);
end $$;
revoke all on function public.swift_customer_reward_request(text,boolean) from public,anon;
grant execute on function public.swift_customer_reward_request(text,boolean) to authenticated;
drop policy if exists "customer saves earned reward" on public.user_milestone_redemptions;
drop policy if exists "customer updates earned reward" on public.user_milestone_redemptions;
notify pgrst,'reload schema';
commit;
