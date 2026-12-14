-- 002: 승인한 문항의 근거 문장이 새 자료에 남아 있지 않으면 자료 변경을 막는다.
-- 이유: 001에서는 승인할 때만 근거 문장이 자료에 있는지 검사해서, 승인한 뒤 자료를 바꾸면
--       승인한 문항의 근거가 자료에 없는 상태가 만들어졌다(docs/evidence/b1-source-change-after-approval.md).
-- 적용: Supabase SQL 편집기에서 001 다음에 실행한다. 함수 본문만 바꾸고 트리거와 권한은 그대로다.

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
end $$;
