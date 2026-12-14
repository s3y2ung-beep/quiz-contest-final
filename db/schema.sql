-- db/schema.sql : 퀴즈 대회 앱 DB 정의 (public.qz_* 만)
-- 출처: Supabase 프로젝트를 읽기 전용으로 조회한 결과 (2026-12-14, 마이그레이션 001, 002 적용 상태)
-- 이 세션이 확인한 것: 파일 읽기, 비밀 값 패턴 검색(0건), 002 수정(승인한 문항의 근거 검사) 반영 여부. 빈 DB에 실행해 보지는 않음
-- 범위: 테이블, 제약, 인덱스, RLS, 정책, 함수(security definer, search_path), 트리거, 권한
-- 주의: auth 스키마, Supabase 기본 스키마 권한(public 스키마 USAGE 등)은 넣지 않음

-- =====================================================================
-- 1. 테이블
-- =====================================================================

create table public.qz_profiles (
  user_id uuid not null,
  display_name text not null,
  role text not null
);

create table public.qz_contests (
  id uuid default gen_random_uuid() not null,
  setter_id uuid not null,
  title text not null,
  starts_at timestamp with time zone not null,
  ends_at timestamp with time zone not null,
  created_at timestamp with time zone default now() not null
);

create table public.qz_contest_sources (
  contest_id uuid not null,
  source_text text default ''::text not null
);

create table public.qz_questions (
  id uuid default gen_random_uuid() not null,
  contest_id uuid not null,
  body text not null,
  choices jsonb not null,
  correct_choice integer not null,
  approved boolean default false not null,
  criterion text default ''::text not null,
  evidence text default ''::text not null,
  evidence_source text default ''::text not null,
  source_kind text default 'manual'::text not null,
  created_at timestamp with time zone default now() not null
);

create table public.qz_attempts (
  id uuid default gen_random_uuid() not null,
  contest_id uuid not null,
  player_id uuid not null,
  started_at timestamp with time zone default now() not null,
  submitted_at timestamp with time zone,
  score integer,
  late boolean default false not null,
  leave_count integer default 0 not null,
  layout jsonb not null
);

create table public.qz_responses (
  attempt_id uuid not null,
  question_id uuid not null,
  choice integer not null
);

-- =====================================================================
-- 2. 제약조건 (PK, UNIQUE, CHECK 먼저, FK는 맨 뒤)
-- =====================================================================

-- qz_profiles
alter table public.qz_profiles add constraint qz_profiles_pkey PRIMARY KEY (user_id);
alter table public.qz_profiles add constraint qz_profiles_display_name_check
  CHECK (((char_length(btrim(display_name)) >= 1) AND (char_length(btrim(display_name)) <= 40)));
alter table public.qz_profiles add constraint qz_profiles_role_check
  CHECK ((role = ANY (ARRAY['setter'::text, 'player'::text])));

-- qz_contests
alter table public.qz_contests add constraint qz_contests_pkey PRIMARY KEY (id);
alter table public.qz_contests add constraint qz_contests_length
  CHECK ((((ends_at - starts_at) >= '00:06:00'::interval) AND ((ends_at - starts_at) <= '24:00:00'::interval)));
alter table public.qz_contests add constraint qz_contests_title_check
  CHECK (((char_length(btrim(title)) >= 1) AND (char_length(btrim(title)) <= 100)));

-- qz_contest_sources
alter table public.qz_contest_sources add constraint qz_contest_sources_pkey PRIMARY KEY (contest_id);
alter table public.qz_contest_sources add constraint qz_contest_sources_source_text_check
  CHECK ((char_length(source_text) <= 20000));

-- qz_questions
alter table public.qz_questions add constraint qz_questions_pkey PRIMARY KEY (id);
alter table public.qz_questions add constraint qz_questions_body_check
  CHECK (((char_length(btrim(body)) >= 1) AND (char_length(btrim(body)) <= 500)));
alter table public.qz_questions add constraint qz_questions_choices_check
  CHECK (((jsonb_typeof(choices) = 'array'::text) AND (jsonb_array_length(choices) = 4)));
alter table public.qz_questions add constraint qz_questions_correct_choice_check
  CHECK (((correct_choice >= 1) AND (correct_choice <= 4)));
alter table public.qz_questions add constraint qz_questions_criterion_check
  CHECK ((char_length(criterion) <= 500));
alter table public.qz_questions add constraint qz_questions_evidence_check
  CHECK ((char_length(evidence) <= 1000));
alter table public.qz_questions add constraint qz_questions_evidence_source_check
  CHECK ((char_length(evidence_source) <= 500));
alter table public.qz_questions add constraint qz_questions_source_kind_check
  CHECK ((source_kind = ANY (ARRAY['manual'::text, 'ai'::text])));

-- qz_attempts
alter table public.qz_attempts add constraint qz_attempts_pkey PRIMARY KEY (id);
alter table public.qz_attempts add constraint qz_attempts_once UNIQUE (contest_id, player_id);
alter table public.qz_attempts add constraint qz_attempts_leave_count_check CHECK ((leave_count >= 0));
alter table public.qz_attempts add constraint qz_attempts_score_check CHECK (((score IS NULL) OR (score >= 0)));

-- qz_responses
alter table public.qz_responses add constraint qz_responses_pkey PRIMARY KEY (attempt_id, question_id);
alter table public.qz_responses add constraint qz_responses_choice_check CHECK (((choice >= 1) AND (choice <= 4)));

-- 외래 키
alter table public.qz_profiles add constraint qz_profiles_user_id_fkey
  FOREIGN KEY (user_id) REFERENCES auth.users(id) ON DELETE CASCADE;
alter table public.qz_contests add constraint qz_contests_setter_id_fkey
  FOREIGN KEY (setter_id) REFERENCES public.qz_profiles(user_id);
alter table public.qz_contest_sources add constraint qz_contest_sources_contest_id_fkey
  FOREIGN KEY (contest_id) REFERENCES public.qz_contests(id) ON DELETE CASCADE;
alter table public.qz_questions add constraint qz_questions_contest_id_fkey
  FOREIGN KEY (contest_id) REFERENCES public.qz_contests(id) ON DELETE CASCADE;
alter table public.qz_attempts add constraint qz_attempts_contest_id_fkey
  FOREIGN KEY (contest_id) REFERENCES public.qz_contests(id) ON DELETE CASCADE;
alter table public.qz_attempts add constraint qz_attempts_player_id_fkey
  FOREIGN KEY (player_id) REFERENCES public.qz_profiles(user_id);
alter table public.qz_responses add constraint qz_responses_attempt_id_fkey
  FOREIGN KEY (attempt_id) REFERENCES public.qz_attempts(id) ON DELETE CASCADE;
alter table public.qz_responses add constraint qz_responses_question_id_fkey
  FOREIGN KEY (question_id) REFERENCES public.qz_questions(id) ON DELETE CASCADE;

-- =====================================================================
-- 3. 인덱스 (제약이 만든 인덱스는 제외)
-- =====================================================================

CREATE INDEX qz_questions_contest_idx ON public.qz_questions USING btree (contest_id);

-- =====================================================================
-- 4. RLS (여섯 표 모두 켜짐, FORCE는 꺼짐)
-- =====================================================================

alter table public.qz_profiles enable row level security;
alter table public.qz_contests enable row level security;
alter table public.qz_contest_sources enable row level security;
alter table public.qz_questions enable row level security;
alter table public.qz_attempts enable row level security;
alter table public.qz_responses enable row level security;

-- =====================================================================
-- 5. 함수 (모두 owner=postgres, 트리거 함수 4개 포함)
--    security definer 함수는 모두 search_path='' 이다.
--    qz_limit_seconds 만 security invoker 이다.
-- =====================================================================

CREATE OR REPLACE FUNCTION public.qz_limit_seconds()
 RETURNS integer
 LANGUAGE sql
 IMMUTABLE
AS $function$ select 300 $function$;

CREATE OR REPLACE FUNCTION public.qz_contest_status(p_contest uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
end $function$;

CREATE OR REPLACE FUNCTION public.qz_init_profile(p_role text, p_name text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
end $function$;

CREATE OR REPLACE FUNCTION public.qz_start_attempt(p_contest uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
end $function$;

CREATE OR REPLACE FUNCTION public.qz_get_attempt(p_contest uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
end $function$;

CREATE OR REPLACE FUNCTION public.qz_submit_answers(p_contest uuid, p_answers jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
end $function$;

CREATE OR REPLACE FUNCTION public.qz_my_answers(p_contest uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
end $function$;

CREATE OR REPLACE FUNCTION public.qz_record_leave(p_attempt uuid)
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_uid uuid := auth.uid(); v_n int;
begin
  if v_uid is null then raise exception '막힘: 로그인이 필요함'; end if;
  update public.qz_attempts set leave_count = leave_count + 1
   where id = p_attempt and player_id = v_uid and submitted_at is null
   returning leave_count into v_n;
  if not found then raise exception '막힘: 기록할 수 없는 응시임'; end if;
  return v_n;
end $function$;

CREATE OR REPLACE FUNCTION public.qz_list_attempts(p_contest uuid)
 RETURNS TABLE(attempt_id uuid, name text, started_at timestamp with time zone, submitted_at timestamp with time zone, late boolean, score integer, leave_count integer)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if not exists (select 1 from public.qz_contests c where c.id = p_contest and c.setter_id = auth.uid()) then
    raise exception '막힘: 이 대회의 출제자만 볼 수 있음';
  end if;
  return query
    select a.id, p.display_name, a.started_at, a.submitted_at, a.late, a.score, a.leave_count
      from public.qz_attempts a join public.qz_profiles p on p.user_id = a.player_id
     where a.contest_id = p_contest
     order by a.started_at;
end $function$;

CREATE OR REPLACE FUNCTION public.qz_leaderboard(p_contest uuid)
 RETURNS TABLE(rank integer, name text, score integer, elapsed integer)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select (rank() over (order by t.score desc, t.elapsed asc))::int as rank, t.name, t.score, t.elapsed
    from (
      select p.display_name as name, a.score,
             floor(extract(epoch from (a.submitted_at - a.started_at)))::int as elapsed
        from public.qz_attempts a
        join public.qz_profiles p on p.user_id = a.player_id
       where a.contest_id = p_contest and a.submitted_at is not null and not a.late
    ) t
   order by 1, t.name
$function$;

-- 트리거 함수 -----------------------------------------------------------

CREATE OR REPLACE FUNCTION public.qz_contests_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
end $function$;

CREATE OR REPLACE FUNCTION public.qz_profiles_role_lock()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if new.role is distinct from old.role or new.user_id is distinct from old.user_id then
    raise exception '막힘: 역할은 바꿀 수 없음';
  end if;
  return new;
end $function$;

CREATE OR REPLACE FUNCTION public.qz_questions_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
end $function$;

-- 002 적용 후의 본문
CREATE OR REPLACE FUNCTION public.qz_sources_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare v_starts timestamptz;
begin
  select starts_at into v_starts from public.qz_contests where id = new.contest_id;
  if v_starts is null then raise exception '막힘: 대회가 없음'; end if;
  if now() >= v_starts then raise exception '막힘: 대회가 시작되어 자료를 바꿀 수 없음'; end if;
  if tg_op = 'UPDATE' and new.contest_id <> old.contest_id then
    raise exception '막힘: 대회를 옮길 수 없음';
  end if;
  if exists (
    select 1
      from public.qz_questions q
     where q.contest_id = new.contest_id
       and q.approved
       and position(regexp_replace(btrim(q.evidence), '\s+', ' ', 'g')
                    in regexp_replace(btrim(new.source_text), '\s+', ' ', 'g')) = 0
  ) then
    raise exception '막힘: 승인한 문항의 근거 문장이 새 자료에 없음. 승인을 취소한 뒤 자료를 바꿀 것';
  end if;
  return new;
end $function$;

-- =====================================================================
-- 6. 트리거 (모두 활성)
-- =====================================================================

CREATE TRIGGER qz_contests_guard BEFORE INSERT OR UPDATE ON public.qz_contests
  FOR EACH ROW EXECUTE FUNCTION public.qz_contests_guard();
CREATE TRIGGER qz_profiles_role_lock BEFORE UPDATE ON public.qz_profiles
  FOR EACH ROW EXECUTE FUNCTION public.qz_profiles_role_lock();
CREATE TRIGGER qz_questions_guard BEFORE INSERT OR DELETE OR UPDATE ON public.qz_questions
  FOR EACH ROW EXECUTE FUNCTION public.qz_questions_guard();
CREATE TRIGGER qz_sources_guard BEFORE INSERT OR UPDATE ON public.qz_contest_sources
  FOR EACH ROW EXECUTE FUNCTION public.qz_sources_guard();

-- =====================================================================
-- 7. RLS 정책 (6개. qz_attempts, qz_responses 는 정책이 없어 직접 접근이 모두 막힘)
-- =====================================================================

create policy qz_profiles_select_own on public.qz_profiles
  as permissive for select to authenticated
  using (user_id = (select auth.uid()));

create policy qz_contests_select_all on public.qz_contests
  as permissive for select to anon, authenticated
  using (true);

create policy qz_contests_insert_setter on public.qz_contests
  as permissive for insert to authenticated
  with check (
    setter_id = (select auth.uid())
    and exists (
      select 1 from public.qz_profiles p
       where p.user_id = (select auth.uid()) and p.role = 'setter'::text
    )
  );

create policy qz_contests_update_own on public.qz_contests
  as permissive for update to authenticated
  using (setter_id = (select auth.uid()))
  with check (setter_id = (select auth.uid()));

create policy qz_sources_own on public.qz_contest_sources
  as permissive for all to authenticated
  using (exists (
    select 1 from public.qz_contests c
     where c.id = qz_contest_sources.contest_id and c.setter_id = (select auth.uid())))
  with check (exists (
    select 1 from public.qz_contests c
     where c.id = qz_contest_sources.contest_id and c.setter_id = (select auth.uid())));

create policy qz_questions_own on public.qz_questions
  as permissive for all to authenticated
  using (exists (
    select 1 from public.qz_contests c
     where c.id = qz_questions.contest_id and c.setter_id = (select auth.uid())))
  with check (exists (
    select 1 from public.qz_contests c
     where c.id = qz_questions.contest_id and c.setter_id = (select auth.uid())));

-- =====================================================================
-- 8. 권한 (현재 상태를 그대로 재현)
--    ACL 글자: a=INSERT r=SELECT w=UPDATE d=DELETE D=TRUNCATE x=REFERENCES t=TRIGGER m=MAINTAIN
-- =====================================================================

-- 표: 먼저 모두 거두고 현재 상태만 다시 준다.
revoke all on table
  public.qz_profiles, public.qz_contests, public.qz_contest_sources,
  public.qz_questions, public.qz_attempts, public.qz_responses
  from public, anon, authenticated, service_role;

-- service_role: 모든 표에서 TRUNCATE, REFERENCES, TRIGGER, MAINTAIN 만 (SELECT, INSERT, UPDATE, DELETE 없음)
grant truncate, references, trigger, maintain on table
  public.qz_profiles, public.qz_contests, public.qz_contest_sources,
  public.qz_questions, public.qz_attempts, public.qz_responses
  to service_role;

-- anon
grant select on table public.qz_contests to anon;

-- authenticated (표 단위)
grant select on table public.qz_profiles to authenticated;
grant select on table public.qz_contests to authenticated;
grant select, insert, update on table public.qz_contest_sources to authenticated;
grant select, delete on table public.qz_questions to authenticated;
-- qz_attempts, qz_responses: anon, authenticated 권한 없음

-- authenticated (열 단위)
grant insert (setter_id, title, starts_at, ends_at) on public.qz_contests to authenticated;
grant update (title, starts_at, ends_at) on public.qz_contests to authenticated;

grant insert (contest_id, body, choices, correct_choice, criterion, evidence, evidence_source, source_kind)
  on public.qz_questions to authenticated;
grant update (body, choices, correct_choice, approved, criterion, evidence, evidence_source)
  on public.qz_questions to authenticated;

-- 함수 실행 권한 (소유자 postgres 는 항상 실행 가능)
revoke all on function public.qz_limit_seconds() from public, anon, authenticated, service_role;

revoke all on function public.qz_contest_status(uuid) from public, anon, authenticated, service_role;
grant execute on function public.qz_contest_status(uuid) to anon, authenticated;

revoke all on function public.qz_leaderboard(uuid) from public, anon, authenticated, service_role;
grant execute on function public.qz_leaderboard(uuid) to anon, authenticated;

revoke all on function public.qz_get_attempt(uuid) from public, anon, authenticated, service_role;
grant execute on function public.qz_get_attempt(uuid) to authenticated;

revoke all on function public.qz_init_profile(text, text) from public, anon, authenticated, service_role;
grant execute on function public.qz_init_profile(text, text) to authenticated;

revoke all on function public.qz_list_attempts(uuid) from public, anon, authenticated, service_role;
grant execute on function public.qz_list_attempts(uuid) to authenticated;

revoke all on function public.qz_my_answers(uuid) from public, anon, authenticated, service_role;
grant execute on function public.qz_my_answers(uuid) to authenticated;

revoke all on function public.qz_record_leave(uuid) from public, anon, authenticated, service_role;
grant execute on function public.qz_record_leave(uuid) to authenticated;

revoke all on function public.qz_start_attempt(uuid) from public, anon, authenticated, service_role;
grant execute on function public.qz_start_attempt(uuid) to authenticated;

revoke all on function public.qz_submit_answers(uuid, jsonb) from public, anon, authenticated, service_role;
grant execute on function public.qz_submit_answers(uuid, jsonb) to authenticated;

-- 트리거 함수 4개(qz_contests_guard, qz_profiles_role_lock, qz_questions_guard, qz_sources_guard):
-- 현재 ACL 이 비어 있음(기본값). 즉 PUBLIC 에 EXECUTE 가 열려 있는 상태이며, 위에서는 건드리지 않았다.
