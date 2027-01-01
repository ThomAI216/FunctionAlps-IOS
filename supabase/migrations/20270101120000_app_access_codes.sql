-- The app's entrance (owner, 2027-01-01): a private beta. Nobody new comes in without a code, and the code says which group they belong to.
-- People who already have an account never need one.
-- 1. `app_access_codes`: the codes. `app_access_uses`: who came in with which. `app_access_tries`: wrong tries, kept one day.
--    `app_access_door`: one row; while `closed_from` is NULL the door is open to everybody, as before.
-- 2. The app reads none of these tables (no policy, no grant). It asks three functions: is this code good, may I come in, take this code.
-- 3. A code grants its access through the existing `grant_member_entitlement`, never below what the member already holds.
-- APPLIED live 2027-01-01 (version 20270101122946), after a local run and a rolled-back rehearsal.
-- Additive: nothing that exists is changed. Nothing changes for anybody until `closed_from` is set.

create table public.app_access_codes (
  id           uuid primary key default gen_random_uuid(),
  code         text not null unique check (code ~ '^[A-Z0-9]([A-Z0-9-]{2,22})[A-Z0-9]$'),
  label        text not null,
  group_key    text not null check (group_key in ('beta', 'family', 'client', 'guest')),
  access_type  text not null check (access_type in ('full_access', 'beta', 'discovery')),
  days         integer check (days > 0),
  max_uses     integer not null check (max_uses > 0),
  uses         integer not null default 0 check (uses >= 0 and uses <= max_uses),
  starts_track boolean not null default true,
  active       boolean not null default false,
  expires_at   timestamptz,
  created_at   timestamptz not null default now()
);
comment on table public.app_access_codes is 'Entrance codes of the iOS app. Server only.';

create table public.app_access_uses (
  patient_id uuid primary key references public.patients(id) on delete cascade,
  code_id    uuid not null references public.app_access_codes(id),
  group_key  text not null,
  used_at    timestamptz not null default now()
);
create index app_access_uses_code on public.app_access_uses(code_id);
comment on table public.app_access_uses is 'Who came in with which entrance code. Server only.';

create table public.app_access_tries (
  who   text not null,
  hour  timestamptz not null,
  tries integer not null default 1,
  primary key (who, hour)
);
comment on table public.app_access_tries is 'Wrong entrance codes per hour. `who` is a salted hash, never an address. Kept one day.';

create table public.app_access_door (
  one         boolean primary key default true check (one),
  closed_from timestamptz,
  salt        text not null default encode(extensions.gen_random_bytes(16), 'hex')
);
insert into public.app_access_door default values;
comment on table public.app_access_door is 'Members created from closed_from on need a code. NULL: the door is open.';

alter table public.app_access_codes enable row level security;
alter table public.app_access_uses  enable row level security;
alter table public.app_access_tries enable row level security;
alter table public.app_access_door  enable row level security;
revoke all on public.app_access_codes, public.app_access_uses, public.app_access_tries, public.app_access_door from public, anon, authenticated;

-- As people type it: capitals, no spaces, no accents on the E of BÊTA.
create function public._app_code_norm(p_code text) returns text
language sql immutable set search_path = ''
as $$ select translate(upper(regexp_replace(left(coalesce(p_code, ''), 60), '[\s_.]', '', 'g')), 'ÉÈÊËÀÂÄÎÏÔÖÙÛÜÇ', 'EEEEAAAIIOOUUUC') $$;

-- One look at a code. Ten wrong tries an hour for one caller, a thousand for everybody together; then only time helps.
create function public._app_code_look(p_code text, p_who text) returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare
  v_hour timestamptz := date_trunc('hour', now());
  v_who  text := md5(p_who || (select salt from public.app_access_door));
  c      public.app_access_codes;
begin
  delete from public.app_access_tries where hour < now() - interval '1 day';
  if coalesce((select tries from public.app_access_tries where who = v_who and hour = v_hour), 0) >= 10
     or coalesce((select sum(tries) from public.app_access_tries where hour = v_hour), 0) >= 1000 then
    return jsonb_build_object('ok', false, 'reason', 'wait');
  end if;
  select * into c from public.app_access_codes
   where code = public._app_code_norm(p_code) and active and (expires_at is null or expires_at > now());
  if not found then
    insert into public.app_access_tries (who, hour) values (v_who, v_hour)
    on conflict (who, hour) do update set tries = public.app_access_tries.tries + 1;
    return jsonb_build_object('ok', false, 'reason', 'unknown');
  end if;
  if c.uses >= c.max_uses then return jsonb_build_object('ok', false, 'reason', 'full'); end if;
  return jsonb_build_object('ok', true, 'group', c.group_key, 'id', c.id);
end $$;

-- Before there is an account: is this code good? It takes no place yet.
create function public.app_code_check(p_code text) returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare
  h jsonb := coalesce(nullif(current_setting('request.headers', true), ''), '{}')::jsonb;
begin
  return public._app_code_look(p_code, coalesce(h->>'cf-connecting-ip', h->>'x-real-ip', 'nobody')) - 'id';
end $$;

-- May this member come in? Everybody who was here before the door closed, everybody the practice let in, everybody with a code.
create function public.member_app_entry() returns jsonb
language plpgsql stable security definer set search_path = ''
as $$
declare
  v_pid    uuid := (select id from public.patients where auth_user_id = auth.uid() limit 1);
  v_closed timestamptz := (select closed_from from public.app_access_door);
  v_group  text;
begin
  if v_pid is null then return jsonb_build_object('state', 'unknown'); end if;
  select group_key into v_group from public.app_access_uses where patient_id = v_pid;
  if v_group is not null or v_closed is null or public.is_demo_user()
     or exists (select 1 from public.patients p where p.id = v_pid and (p.created_at < v_closed or p.care_stage::text = 'lead'))
     or exists (select 1 from public.member_entitlements e where e.patient_id = v_pid and e.access_type in ('full_access', 'paid', 'beta', 'lead')
                  and e.status in ('active', 'grace') and (e.expires_at is null or e.expires_at > now())) then
    return jsonb_build_object('state', 'open', 'group', v_group);
  end if;
  return jsonb_build_object('state', 'code', 'group', null);
end $$;

-- The member takes the code: one place, its access, and the fourteen days, which start when they open the app.
create function public.member_redeem_code(p_code text) returns jsonb
language plpgsql security definer set search_path = ''
as $$
declare
  v_pid  uuid := (select id from public.patients where auth_user_id = auth.uid() limit 1);
  v_look jsonb;
  v_had  text;
  c      public.app_access_codes;
begin
  if v_pid is null then return jsonb_build_object('ok', false, 'reason', 'no_member'); end if;
  if public.is_demo_user() then return jsonb_build_object('ok', false, 'reason', 'unknown'); end if;
  -- one code for one member: a second tap, or a second phone, changes nothing
  perform pg_advisory_xact_lock(hashtextextended('app_access:' || v_pid::text, 0));
  select group_key into v_had from public.app_access_uses where patient_id = v_pid;
  if v_had is not null then return jsonb_build_object('ok', true, 'group', v_had); end if;

  v_look := public._app_code_look(p_code, v_pid::text);
  if not (v_look->>'ok')::boolean then return v_look; end if;
  -- the last place goes to one person only
  update public.app_access_codes set uses = uses + 1
   where id = (v_look->>'id')::uuid and active and uses < max_uses returning * into c;
  if not found then return jsonb_build_object('ok', false, 'reason', 'full'); end if;
  insert into public.app_access_uses (patient_id, code_id, group_key) values (v_pid, c.id, c.group_key);

  if c.access_type <> 'discovery' and public.member_access_rank(c.access_type) > coalesce((
       select max(public.member_access_rank(e.access_type)) from public.member_entitlements e
        where e.patient_id = v_pid and e.status in ('active', 'grace') and (e.expires_at is null or e.expires_at > now())), -1) then
    perform public.grant_member_entitlement(v_pid, c.access_type,
      case c.access_type when 'beta' then 'beta_1_month' else 'full_access_manual' end, c.days,
      case c.access_type when 'beta' then 'beta_program' else 'manual_admin' end);
  end if;
  if c.starts_track and exists (select 1 from public.app_track where code = 'foundation_v1' and active) then
    insert into public.member_track_enrollment (patient_id, track_code, source, started_at, invited_at)
    values (v_pid, 'foundation_v1', 'staff', null, now()) on conflict (patient_id, track_code) do nothing;
  end if;
  return jsonb_build_object('ok', true, 'group', c.group_key);
end $$;

revoke all on function public._app_code_norm(text), public._app_code_look(text, text), public.app_code_check(text),
  public.member_app_entry(), public.member_redeem_code(text) from public, anon, authenticated;
grant execute on function public.app_code_check(text) to anon, authenticated;
grant execute on function public.member_app_entry(), public.member_redeem_code(text) to authenticated;
