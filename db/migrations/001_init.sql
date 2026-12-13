-- 퀴즈 대회 앱 DB 정의 (docs/DESIGN.md 3~5절)
-- Supabase SQL Editor에 통째로 붙여 넣어 한 번 실행함. 모든 테이블 이름은 qz_로 시작함.

-- ───────────────────────── 상수 ─────────────────────────
create or replace function public.qz_limit_seconds() returns int
language sql immutable as $$ select 300 $$;

-- ───────────────────────── 테이블 ─────────────────────────
create table if not exists public.qz_profiles (
  user_id uuid primary key references auth.users(id) on delete cascade,
  display_name text not null check (char_length(btrim(display_name)) between 1 and 40),
  role text not null check (role in ('setter', 'player'))
);

create table if not exists public.qz_contests (
  id uuid primary key default gen_random_uuid(),
  setter_id uuid not null references public.qz_profiles(user_id),
  title text not null check (char_length(btrim(title)) between 1 and 100),
  starts_at timestamptz not null,
  ends_at timestamptz not null,
  created_at timestamptz not null default now(),
  constraint qz_contests_length check (
    ends_at - starts_at >= interval '6 minutes' and ends_at - starts_at <= interval '24 hours')
);

create table if not exists public.qz_contest_sources (
  contest_id uuid primary key references public.qz_contests(id) on delete cascade,
  source_text text not null default '' check (char_length(source_text) <= 20000)
);

create table if not exists public.qz_questions (
  id uuid primary key default gen_random_uuid(),
  contest_id uuid not null references public.qz_contests(id) on delete cascade,
  body text not null check (char_length(btrim(body)) between 1 and 500),
  choices jsonb not null check (jsonb_typeof(choices) = 'array' and jsonb_array_length(choices) = 4),
  correct_choice int not null check (correct_choice between 1 and 4),
  approved boolean not null default false,
  criterion text not null default '' check (char_length(criterion) <= 500),
  evidence text not null default '' check (char_length(evidence) <= 1000),
  evidence_source text not null default '' check (char_length(evidence_source) <= 500),
  source_kind text not null default 'manual' check (source_kind in ('manual', 'ai')),
  created_at timestamptz not null default now()
);
create index if not exists qz_questions_contest_idx on public.qz_questions(contest_id);

create table if not exists public.qz_attempts (
  id uuid primary key default gen_random_uuid(),
  contest_id uuid not null references public.qz_contests(id) on delete cascade,
  player_id uuid not null references public.qz_profiles(user_id),
  started_at timestamptz not null default now(),
  submitted_at timestamptz,
  score int check (score is null or score >= 0),
  late boolean not null default false,
  leave_count int not null default 0 check (leave_count >= 0),
  layout jsonb not null,
  constraint qz_attempts_once unique (contest_id, player_id)
);

create table if not exists public.qz_responses (
  attempt_id uuid not null references public.qz_attempts(id) on delete cascade,
  question_id uuid not null references public.qz_questions(id) on delete cascade,
  choice int not null check (choice between 1 and 4),
  primary key (attempt_id, question_id)
);

-- ───────────────────────── RLS 켜기 ─────────────────────────
alter table public.qz_profiles enable row level security;
alter table public.qz_contests enable row level security;
alter table public.qz_contest_sources enable row level security;
alter table public.qz_questions enable row level security;
alter table public.qz_attempts enable row level security;
alter table public.qz_responses enable row level security;

-- ───────────────────────── 테이블 권한(기본 거부) ─────────────────────────
revoke all on table public.qz_profiles, public.qz_contests, public.qz_contest_sources,
  public.qz_questions, public.qz_attempts, public.qz_responses from anon, authenticated;

grant select on public.qz_profiles to authenticated;
grant select on public.qz_contests to anon, authenticated;
grant insert (setter_id, title, starts_at, ends_at), update (title, starts_at, ends_at)
  on public.qz_contests to authenticated;
grant select, insert, update on public.qz_contest_sources to authenticated;
grant select, delete on public.qz_questions to authenticated;
grant insert (contest_id, body, choices, correct_choice, criterion, evidence, evidence_source, source_kind),
  update (body, choices, correct_choice, approved, criterion, evidence, evidence_source)
  on public.qz_questions to authenticated;
-- qz_attempts, qz_responses: 직접 권한 없음(RPC 함수로만 접근)

-- ───────────────────────── RLS 정책 ─────────────────────────
drop policy if exists qz_profiles_select_own on public.qz_profiles;
create policy qz_profiles_select_own on public.qz_profiles
  for select to authenticated using (user_id = (select auth.uid()));

drop policy if exists qz_contests_select_all on public.qz_contests;
create policy qz_contests_select_all on public.qz_contests
  for select to anon, authenticated using (true);

drop policy if exists qz_contests_insert_setter on public.qz_contests;
create policy qz_contests_insert_setter on public.qz_contests
  for insert to authenticated with check (
    setter_id = (select auth.uid())
    and exists (select 1 from public.qz_profiles p where p.user_id = (select auth.uid()) and p.role = 'setter'));

drop policy if exists qz_contests_update_own on public.qz_contests;
create policy qz_contests_update_own on public.qz_contests
  for update to authenticated
  using (setter_id = (select auth.uid())) with check (setter_id = (select auth.uid()));

drop policy if exists qz_sources_own on public.qz_contest_sources;
create policy qz_sources_own on public.qz_contest_sources
  for all to authenticated
  using (exists (select 1 from public.qz_contests c where c.id = contest_id and c.setter_id = (select auth.uid())))
  with check (exists (select 1 from public.qz_contests c where c.id = contest_id and c.setter_id = (select auth.uid())));

drop policy if exists qz_questions_own on public.qz_questions;
create policy qz_questions_own on public.qz_questions
  for all to authenticated
  using (exists (select 1 from public.qz_contests c where c.id = contest_id and c.setter_id = (select auth.uid())))
  with check (exists (select 1 from public.qz_contests c where c.id = contest_id and c.setter_id = (select auth.uid())));

-- ───────────────────────── 트리거 ─────────────────────────
create or replace function public.qz_profiles_role_lock() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.role is distinct from old.role or new.user_id is distinct from old.user_id then
    raise exception '막힘: 역할은 바꿀 수 없음';
  end if;
  return new;
end $$;
drop trigger if exists qz_profiles_role_lock on public.qz_profiles;
create trigger qz_profiles_role_lock before update on public.qz_profiles
  for each row execute function public.qz_profiles_role_lock();

create or replace function public.qz_contests_guard() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'INSERT' then
    if new.starts_at < now() then
      raise exception '막힘: 시작 시각은 지금 이후여야 함';
    end if;
  else
    if now() >= old.starts_at then
      raise exception '막힘: 대회가 시작되어 바꿀 수 없음';
    end if;
    if new.setter_id is distinct from old.setter_id then
      raise exception '막힘: 출제자를 바꿀 수 없음';
    end if;
    if new.starts_at < now() then
      raise exception '막힘: 시작 시각은 지금 이후여야 함';
    end if;
  end if;
  return new;
end $$;
drop trigger if exists qz_contests_guard on public.qz_contests;
create trigger qz_contests_guard before insert or update on public.qz_contests
  for each row execute function public.qz_contests_guard();

create or replace function public.qz_sources_guard() returns trigger
language plpgsql security definer set search_path = '' as $$
declare v_starts timestamptz;
begin
  select starts_at into v_starts from public.qz_contests where id = new.contest_id;
  if v_starts is null then raise exception '막힘: 대회가 없음'; end if;
  if now() >= v_starts then raise exception '막힘: 대회가 시작되어 자료를 바꿀 수 없음'; end if;
  if tg_op = 'UPDATE' and new.contest_id <> old.contest_id then
    raise exception '막힘: 대회를 옮길 수 없음';
  end if;
  return new;
end $$;
drop trigger if exists qz_sources_guard on public.qz_contest_sources;
create trigger qz_sources_guard before insert or update on public.qz_contest_sources
  for each row execute function public.qz_sources_guard();

create or replace function public.qz_questions_guard() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  v_contest uuid;
  v_starts timestamptz;
  v_src text;
  v_all text;
  v_i int;
  v_ch jsonb;
begin
  if tg_op = 'DELETE' then v_contest := old.contest_id; else v_contest := new.contest_id; end if;
  if tg_op = 'UPDATE' and new.contest_id <> old.contest_id then
    raise exception '막힘: 대회를 옮길 수 없음';
  end if;

  select starts_at into v_starts from public.qz_contests where id = v_contest;
  if v_starts is null then raise exception '막힘: 대회가 없음'; end if;
  if now() >= v_starts then
    raise exception '막힘: 대회가 시작되어 문항을 바꿀 수 없음';
  end if;
  if tg_op = 'DELETE' then return old; end if;

  if tg_op = 'INSERT' and new.approved then
    raise exception '막힘: 문항은 초안으로 시작해야 함';
  end if;

  for v_i in 0..3 loop
    v_ch := new.choices -> v_i;
    if jsonb_typeof(v_ch) is distinct from 'string' then
      raise exception '막힘: 선택지는 글자 4개여야 함';
    end if;
  end loop;

  if new.approved then
    for v_i in 0..3 loop
      if btrim(new.choices ->> v_i) = '' then
        raise exception '막힘: 비어 있는 선택지가 있음';
      end if;
    end loop;
    if (select count(distinct btrim(c)) from jsonb_array_elements_text(new.choices) c) < 4 then
      raise exception '막힘: 선택지 4개가 서로 달라야 함';
    end if;

    v_all := new.body || ' ' || (select string_agg(c, ' ') from jsonb_array_elements_text(new.choices) c);
    if v_all ~ '(가장|최초|최고|제일|최대|최소)' and btrim(new.criterion) = '' then
      raise exception '막힘: 최상급 표현이 있어 판단 기준이 필요함';
    end if;

    if btrim(new.evidence) = '' then
      raise exception '막힘: 근거 문장이 필요함';
    end if;
    if btrim(new.evidence_source) = '' then
      raise exception '막힘: 근거의 출처가 필요함';
    end if;

    select source_text into v_src from public.qz_contest_sources where contest_id = new.contest_id;
    v_src := coalesce(v_src, '');
    if position(regexp_replace(btrim(new.evidence), '\s+', ' ', 'g')
                in regexp_replace(btrim(v_src), '\s+', ' ', 'g')) = 0 then
      raise exception '막힘: 근거 문장이 대회 자료에 없음';
    end if;
  end if;
  return new;
end $$;
drop trigger if exists qz_questions_guard on public.qz_questions;
create trigger qz_questions_guard before insert or update or delete on public.qz_questions
  for each row execute function public.qz_questions_guard();

-- ───────────────────────── RPC 함수 ─────────────────────────
-- 프로필 만들기(역할은 한 번만 정함)
create or replace function public.qz_init_profile(p_role text, p_name text) returns void
language plpgsql security definer set search_path = '' as $$
declare v_uid uuid := auth.uid();
begin
  if v_uid is null then raise exception '막힘: 로그인이 필요함'; end if;
  if p_role not in ('setter', 'player') then raise exception '막힘: 역할이 올바르지 않음'; end if;
  if p_name is null or char_length(btrim(p_name)) not between 1 and 40 then
    raise exception '막힘: 이름은 1~40자여야 함';
  end if;
  insert into public.qz_profiles(user_id, display_name, role) values (v_uid, btrim(p_name), p_role)
    on conflict (user_id) do nothing;
  if not found then raise exception '막힘: 역할은 이미 정해졌고 바꿀 수 없음'; end if;
end $$;

-- 응시 시작(이미 있으면 그 응시를 이어 감)
create or replace function public.qz_start_attempt(p_contest uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_role text;
  c public.qz_contests%rowtype;
  v_id uuid;
  v_count int;
  v_layout jsonb;
begin
  if v_uid is null then raise exception '막힘: 로그인이 필요함'; end if;
  select role into v_role from public.qz_profiles where user_id = v_uid;
  if v_role is distinct from 'player' then raise exception '막힘: 응시자만 응시할 수 있음'; end if;
  select * into c from public.qz_contests where id = p_contest;
  if not found then raise exception '막힘: 대회가 없음'; end if;
  if c.setter_id = v_uid then raise exception '막힘: 출제자는 자기 대회에 응시할 수 없음'; end if;

  select id into v_id from public.qz_attempts where contest_id = p_contest and player_id = v_uid;
  if found then
    return jsonb_build_object('attempt_id', v_id, 'created', false);
  end if;

  if now() < c.starts_at or now() > c.ends_at then
    raise exception '막힘: 대회 시간이 아님';
  end if;
  select count(*) into v_count from public.qz_questions where contest_id = p_contest and approved;
  if v_count < 5 or v_count > 20 then
    raise exception '막힘: 승인한 문항이 5개 이상 20개 이하여야 함';
  end if;

  select jsonb_agg(
           jsonb_build_object(
             'q', q.id,
             'c', (select jsonb_agg(n order by hashtext(q.id::text || ':' || n::text || ':' || random()::text))
                   from generate_series(1, 4) n))
           order by random())
    into v_layout
    from public.qz_questions q
   where q.contest_id = p_contest and q.approved;

  insert into public.qz_attempts(contest_id, player_id, layout)
    values (p_contest, v_uid, v_layout)
    on conflict (contest_id, player_id) do nothing
    returning id into v_id;
  if v_id is null then
    select id into v_id from public.qz_attempts where contest_id = p_contest and player_id = v_uid;
    return jsonb_build_object('attempt_id', v_id, 'created', false);
  end if;
  return jsonb_build_object('attempt_id', v_id, 'created', true);
end $$;

-- 응시 화면용 문항(정답 없음). 제한 시간이 지나도 제출 전이면 그대로 돌려줌
create or replace function public.qz_get_attempt(p_contest uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  a public.qz_attempts%rowtype;
  v_questions jsonb;
  v_deadline timestamptz;
begin
  if v_uid is null then raise exception '막힘: 로그인이 필요함'; end if;
  select * into a from public.qz_attempts where contest_id = p_contest and player_id = v_uid;
  if not found then raise exception '막힘: 응시를 시작하지 않았음'; end if;
  if a.submitted_at is not null then
    return jsonb_build_object('submitted', true, 'late', a.late);
  end if;
  v_deadline := a.started_at + make_interval(secs => public.qz_limit_seconds());

  select jsonb_agg(
           jsonb_build_object(
             'id', q.id,
             'body', q.body,
             'choices', (select jsonb_agg(jsonb_build_object('no', t.cn::int, 'text', q.choices ->> (t.cn::int - 1)) order by t.o)
                         from jsonb_array_elements_text(x.e -> 'c') with ordinality as t(cn, o)))
           order by x.eo)
    into v_questions
    from jsonb_array_elements(a.layout) with ordinality as x(e, eo)
    join public.qz_questions q on q.id = (x.e ->> 'q')::uuid;

  return jsonb_build_object(
    'submitted', false,
    'attempt_id', a.id,
    'deadline', v_deadline,
    'server_now', now(),
    'expired', now() > v_deadline,
    'leave_count', a.leave_count,
    'questions', coalesce(v_questions, '[]'::jsonb));
end $$;

-- 답안 제출(서버 시각으로 지각 판정, 서버가 채점)
create or replace function public.qz_submit_answers(p_contest uuid, p_answers jsonb) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  a public.qz_attempts%rowtype;
  v_late boolean;
  v_score int;
begin
  if v_uid is null then raise exception '막힘: 로그인이 필요함'; end if;
  if p_answers is null or jsonb_typeof(p_answers) <> 'array' or jsonb_array_length(p_answers) > 100 then
    raise exception '막힘: 답안 형식이 올바르지 않음';
  end if;
  select * into a from public.qz_attempts
   where contest_id = p_contest and player_id = v_uid for update;
  if not found then raise exception '막힘: 응시를 시작하지 않았음'; end if;
  if a.submitted_at is not null then raise exception '막힘: 이미 냈음'; end if;

  v_late := now() > a.started_at + make_interval(secs => public.qz_limit_seconds());

  insert into public.qz_responses(attempt_id, question_id, choice)
  select distinct on (qid) a.id, qid, ch
    from (
      select (e ->> 'question_id')::uuid as qid, (e ->> 'choice')::int as ch
        from jsonb_array_elements(p_answers) e
       where jsonb_typeof(e) = 'object'
         and (e ->> 'question_id') ~ '^[0-9a-fA-F-]{36}$'
         and (e ->> 'choice') ~ '^[1-4]$'
    ) s
   where exists (select 1 from jsonb_array_elements(a.layout) l where (l ->> 'q')::uuid = s.qid)
   order by qid;

  if v_late then
    v_score := 0;
  else
    select count(*) into v_score
      from public.qz_responses r join public.qz_questions q on q.id = r.question_id
     where r.attempt_id = a.id and r.choice = q.correct_choice;
  end if;

  update public.qz_attempts
     set submitted_at = now(), score = v_score, late = v_late
   where id = a.id;

  return jsonb_build_object('kind', case when v_late then 'late' else 'submitted' end, 'score', v_score);
end $$;

-- 화면 이탈 기록(제출 전 본인 응시에만, 횟수는 늘기만 함)
create or replace function public.qz_record_leave(p_attempt uuid) returns int
language plpgsql security definer set search_path = '' as $$
declare v_uid uuid := auth.uid(); v_n int;
begin
  if v_uid is null then raise exception '막힘: 로그인이 필요함'; end if;
  update public.qz_attempts set leave_count = leave_count + 1
   where id = p_attempt and player_id = v_uid and submitted_at is null
   returning leave_count into v_n;
  if not found then raise exception '막힘: 기록할 수 없는 응시임'; end if;
  return v_n;
end $$;

-- 내 답안과 점수(정답은 공개 시각 뒤에만)
create or replace function public.qz_my_answers(p_contest uuid) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  a public.qz_attempts%rowtype;
  c public.qz_contests%rowtype;
  v_reveal boolean;
  v_rows jsonb;
begin
  if v_uid is null then raise exception '막힘: 로그인이 필요함'; end if;
  select * into a from public.qz_attempts where contest_id = p_contest and player_id = v_uid;
  if not found then return jsonb_build_object('attempt', false); end if;
  select * into c from public.qz_contests where id = p_contest;
  v_reveal := now() >= c.ends_at + make_interval(secs => public.qz_limit_seconds());
  if a.submitted_at is null then
    return jsonb_build_object('attempt', true, 'submitted', false, 'revealed', v_reveal);
  end if;

  select jsonb_agg(
           jsonb_strip_nulls(jsonb_build_object(
             'question_id', q.id,
             'body', q.body,
             'my_choice', case when r.choice is null then null
                          else jsonb_build_object('no', r.choice, 'text', q.choices ->> (r.choice - 1)) end,
             'correct_choice', case when v_reveal
                          then jsonb_build_object('no', q.correct_choice, 'text', q.choices ->> (q.correct_choice - 1)) end,
             'is_correct', case when v_reveal then (r.choice = q.correct_choice) end))
           order by x.eo)
    into v_rows
    from jsonb_array_elements(a.layout) with ordinality as x(e, eo)
    join public.qz_questions q on q.id = (x.e ->> 'q')::uuid
    left join public.qz_responses r on r.attempt_id = a.id and r.question_id = q.id;

  return jsonb_build_object(
    'attempt', true, 'submitted', true, 'late', a.late, 'score', a.score,
    'revealed', v_reveal, 'rows', coalesce(v_rows, '[]'::jsonb));
end $$;

-- 순위표(제한 시간 안에 제출한 응시만, 이메일 없음)
create or replace function public.qz_leaderboard(p_contest uuid)
returns table(rank int, name text, score int, elapsed int)
language sql stable security definer set search_path = '' as $$
  select (rank() over (order by t.score desc, t.elapsed asc))::int as rank, t.name, t.score, t.elapsed
    from (
      select p.display_name as name, a.score,
             floor(extract(epoch from (a.submitted_at - a.started_at)))::int as elapsed
        from public.qz_attempts a
        join public.qz_profiles p on p.user_id = a.player_id
       where a.contest_id = p_contest and a.submitted_at is not null and not a.late
    ) t
   order by 1, t.name
$$;

-- 출제자용 응시 목록
create or replace function public.qz_list_attempts(p_contest uuid)
returns table(attempt_id uuid, name text, started_at timestamptz, submitted_at timestamptz,
              late boolean, score int, leave_count int)
language plpgsql stable security definer set search_path = '' as $$
begin
  if not exists (select 1 from public.qz_contests c where c.id = p_contest and c.setter_id = auth.uid()) then
    raise exception '막힘: 이 대회의 출제자만 볼 수 있음';
  end if;
  return query
    select a.id, p.display_name, a.started_at, a.submitted_at, a.late, a.score, a.leave_count
      from public.qz_attempts a join public.qz_profiles p on p.user_id = a.player_id
     where a.contest_id = p_contest
     order by a.started_at;
end $$;

-- 대회 화면용 요약(비밀 없음)
create or replace function public.qz_contest_status(p_contest uuid) returns jsonb
language plpgsql stable security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_count int;
  a public.qz_attempts%rowtype;
begin
  select count(*) into v_count from public.qz_questions where contest_id = p_contest and approved;
  if v_uid is not null then
    select * into a from public.qz_attempts where contest_id = p_contest and player_id = v_uid;
  end if;
  return jsonb_build_object(
    'now', now(),
    'approved_count', v_count,
    'has_attempt', a.id is not null,
    'submitted', a.submitted_at is not null);
end $$;

-- ───────────────────────── 함수 실행 권한 ─────────────────────────
revoke all on function public.qz_limit_seconds() from public, anon, authenticated;
revoke all on function public.qz_init_profile(text, text) from public, anon, authenticated;
revoke all on function public.qz_start_attempt(uuid) from public, anon, authenticated;
revoke all on function public.qz_get_attempt(uuid) from public, anon, authenticated;
revoke all on function public.qz_submit_answers(uuid, jsonb) from public, anon, authenticated;
revoke all on function public.qz_record_leave(uuid) from public, anon, authenticated;
revoke all on function public.qz_my_answers(uuid) from public, anon, authenticated;
revoke all on function public.qz_leaderboard(uuid) from public, anon, authenticated;
revoke all on function public.qz_list_attempts(uuid) from public, anon, authenticated;
revoke all on function public.qz_contest_status(uuid) from public, anon, authenticated;

grant execute on function public.qz_init_profile(text, text) to authenticated;
grant execute on function public.qz_start_attempt(uuid) to authenticated;
grant execute on function public.qz_get_attempt(uuid) to authenticated;
grant execute on function public.qz_submit_answers(uuid, jsonb) to authenticated;
grant execute on function public.qz_record_leave(uuid) to authenticated;
grant execute on function public.qz_my_answers(uuid) to authenticated;
grant execute on function public.qz_list_attempts(uuid) to authenticated;
grant execute on function public.qz_leaderboard(uuid) to anon, authenticated;
grant execute on function public.qz_contest_status(uuid) to anon, authenticated;
