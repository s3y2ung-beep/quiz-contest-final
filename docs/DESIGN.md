# 설계: 공정한 온라인 퀴즈 대회 웹 앱

- 근거: `docs/PRD.md`의 요구사항 R-xx, 시험 기준 S-xx, 공고(`docs/final-assignment-notice-261204.pdf`)
- 핵심 원칙: 규칙은 DB가 최종으로 강제한다. 서버 코드는 화면에 맞는 응답을 만들고 입력을 먼저 거른다. 화면은 금지한 동작을 막아 보여 줄 뿐이다.

## 1. 구조

```
브라우저 ── Next.js(Vercel) ── Supabase(Postgres, Auth)
              │                     ▲
              └── OpenRouter(AI)    └ RLS + 트리거 + RPC 함수가 규칙 강제
```

- 프레임워크: Next.js App Router, TypeScript
- 인증: Supabase Auth(깃허브 로그인, 이메일·비밀번호). 세션은 `@supabase/ssr`로 쿠키에 둔다.
- DB 접속: 서버와 브라우저 모두 사용자 세션이 실린 publishable 키 클라이언트만 쓴다. secret 키(service_role)는 앱에 쓰지 않는다(S-08). 채점용 계정과 초기 데이터는 대시보드나 MCP로 한 번 만든다.
- 비밀 값: `OPENROUTER_API_KEY`는 서버 환경 변수에만 둔다. 브라우저로 가는 값은 `NEXT_PUBLIC_SUPABASE_URL`, `NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY`, Vercel이 넣는 `NEXT_PUBLIC_VERCEL_GIT_COMMIT_SHA`뿐이다.

## 2. 규칙을 지키는 층

| 층 | 맡은 일 | 이유 |
|---|---|---|
| 화면 | 금지한 단추 숨김, 비활성, 「막힘」 안내(R-26) | 사용자 안내. 보안이 아님 |
| 서버(Route Handler, Server Action) | 로그인 확인, 입력 형식 검사, 한국 시각 변환, AI 호출, 오류 메시지 정리 | 화면과 DB 사이의 번역 |
| DB: RLS | 테이블 행 단위 읽기, 쓰기 허용 범위 | 직접 DB 요청도 막음(S-01~S-03) |
| DB: 트리거, 제약 | 시각 규칙, 승인 조건, 역할 불변, 응시 1회 | 어떤 경로로 와도 강제(S-04, S-05, S-07, S-10) |
| DB: RPC 함수 | 응시 시작, 제출, 이탈 기록, 응시 화면, 내 답안, 순위표 | 서버 시각, 섞기, 채점, 정답 숨김을 한곳에 둠 |

RPC 함수는 `security definer`로 만들고 `set search_path = ''`를 지정한다. 모든 함수는 `revoke execute ... from public`으로 기본 권한을 뺀 뒤 필요한 역할(`anon`, `authenticated`)에만 준다. 함수 안에서 `auth.uid()`로 호출자를 확인한다.

## 3. 데이터 모델

공고 2.7.3항의 이름과 열을 그대로 두고 아래 열과 테이블을 더한다. README.md에 바뀐 구조를 적는다.

```mermaid
erDiagram
  qz_profiles ||--o{ qz_contests : "setter_id"
  qz_profiles ||--o{ qz_attempts : "player_id"
  qz_contests ||--|| qz_contest_sources : "contest_id"
  qz_contests ||--o{ qz_questions : "contest_id"
  qz_contests ||--o{ qz_attempts : "contest_id"
  qz_attempts ||--o{ qz_responses : "attempt_id"
  qz_questions ||--o{ qz_responses : "question_id"
```

| 테이블 | 열(굵게는 공고 목록 밖에서 더한 것) | 제약 |
|---|---|---|
| `qz_profiles` | user_id(pk, auth.users 참조), display_name, role | role은 `setter`/`player`, 한 번 정하면 변경 불가(트리거) |
| `qz_contests` | id, setter_id, title, starts_at, ends_at | 길이 6분~24시간(check), 생성 시 starts_at ≥ now() |
| `qz_contest_sources` | contest_id(pk), source_text | 자료. 출제자만 읽음(정답 근거가 드러나므로 공개 목록과 분리) |
| `qz_questions` | id, contest_id, body, choices(jsonb 4개 문자열), correct_choice(1~4), approved, **criterion, evidence, evidence_source, source_kind** | choices 길이 4, correct_choice 1~4 |
| `qz_attempts` | id, contest_id, player_id, started_at, submitted_at, score, **late, leave_count, layout** | `(contest_id, player_id)` 고유, layout은 섞은 순서(jsonb) |
| `qz_responses` | attempt_id, question_id, choice | `(attempt_id, question_id)` 고유, choice 1~4 |

- 정답이 든 `qz_questions`와 자료가 든 `qz_contest_sources`는 출제자 외에는 읽는 정책이 없다. 열 단위 숨김이 필요 없도록 테이블로 나눴다.
- 제한 시간 300초와 정답 공개 지연 300초는 SQL 함수 `qz_limit_seconds()` 한 곳에 둔다.
- `layout` 형식: `[{ "q": <question_id>, "c": [<원래 선택지 번호>, ...4개 섞은 순서] }, ...]`(문항 순서가 배열 순서)

## 4. 권한(RLS와 권한 부여)

기본은 모든 테이블 RLS 켬, `anon`과 `authenticated`에 테이블 권한을 주지 않고 아래만 준다.

| 테이블 | anon | player | setter(자기 대회) |
|---|---|---|---|
| `qz_profiles` | 없음 | 자기 행 읽기 | 자기 행 읽기 |
| `qz_contests` | 읽기(목록 공개) | 읽기 | 읽기, 추가, 시작 전 수정(트리거가 검증) |
| `qz_contest_sources` | 없음 | 없음 | 자기 대회 읽기, 추가, 시작 전 수정 |
| `qz_questions` | 없음 | 없음 | 자기 대회 읽기, 추가, 시작 전 수정과 삭제 |
| `qz_attempts` | 없음 | 직접 접근 없음(RPC만) | 직접 접근 없음(RPC만) |
| `qz_responses` | 없음 | 직접 접근 없음(RPC만) | 직접 접근 없음(RPC만) |

`qz_profiles`의 insert는 RPC `qz_init_profile`로만 한다. update는 열어 두지 않는다(display_name 변경 기능은 만들지 않음).

## 5. 트리거와 RPC 함수

### 5.1 트리거

| 이름 | 대상 | 하는 일 | 근거 |
|---|---|---|---|
| `qz_profiles_role_lock` | profiles 수정 | role 변경 거부 | R-23, S-10 |
| `qz_contests_guard` | contests 추가, 수정 | 추가: starts_at ≥ now(), 길이 범위. 수정: now() ≥ starts_at이면 거부, 수정 후 값도 검증, setter_id 변경 거부 | R-02, R-06, S-04 |
| `qz_questions_guard` | questions 추가, 수정, 삭제 | 소속 대회의 starts_at이 지났으면 거부(승인과 취소 포함). 승인 전환 시 5.3의 승인 조건 검사 | R-05, R-06, S-07 |
| `qz_sources_guard` | sources 추가, 수정 | 시작 시각 뒤 수정 거부. 승인한 문항 가운데 근거 문장이 새 자료에 없는 것이 있으면 거부(마이그레이션 002에서 더함, 증거 `docs/evidence/b1-source-change-after-approval.md`) | R-05b, R-06 |

### 5.2 RPC 함수(모두 서버 시각 `now()` 기준)

| 함수 | 호출자 | 동작 |
|---|---|---|
| `qz_init_profile(role, display_name)` | 로그인한 사용자 | 행이 없을 때만 저장. 이미 있으면 「막힘」 |
| `qz_start_attempt(contest)` | player | 역할, 대회 시간 안, 승인 문항 5~20개, 자기 대회 아님을 검사. 이미 응시가 있으면 새로 만들지 않고 그 응시를 반환(이어 풀기). 없으면 `insert ... on conflict do nothing`으로 만들고 문항과 선택지를 섞어 `layout`에 저장 |
| `qz_get_attempt(contest)` | 응시한 player | 본인 응시의 문항을 `layout` 순서로 반환. 각 선택지는 `{no: 원래 번호, text}`. 정답은 넣지 않음. 제한 시간이 지나도 제출 전이면 그대로 반환(R-14). 제출 후에는 제출됨 표시만 반환 |
| `qz_submit_answers(attempt, answers)` | 응시한 player | 행 잠금 뒤 이미 제출했으면 「막힘」. `late = now() > started_at + 제한 시간`. 점수는 late이면 0, 아니면 맞힌 수(서버가 계산). 문항이 `layout`에 속하고 choice가 1~4인 답만 저장. `submitted_at = now()`. 결과 종류(제출, 지각)를 반환 |
| `qz_record_leave(attempt)` | 응시한 player | 본인의 제출 전 응시에만 `leave_count + 1`. 반환값은 현재 횟수 |
| `qz_my_answers(contest)` | 응시한 player | 내 점수와 내가 고른 선택지를 반환. `now() ≥ ends_at + 제한 시간`일 때만 각 문항의 정답과 맞음 여부를 포함 |
| `qz_leaderboard(contest)` | anon, authenticated | 5.4의 순위표 반환. 이메일 열 없음 |
| `qz_list_attempts(contest)` | 그 대회 setter | 표시 이름, 시작, 제출, late, 점수, leave_count |

### 5.3 승인 조건(트리거 안에서 검사)

승인으로 바꾸는 행은 아래를 모두 만족해야 한다. 하나라도 어기면 예외를 내고 서버가 「막힘」과 이유로 바꿔 보여 준다.

1. 본문, 선택지, 정답 번호가 유효하다(choices 4개, 모두 비어 있지 않음).
2. 본문이나 선택지에 최상급 표현(가장, 최초, 최고, 제일, 최대, 최소)이 있으면 `criterion`이 비어 있지 않다.
3. `evidence`가 비어 있지 않고, 정규화한 `source_text`(연속 공백과 줄바꿈을 한 칸으로 합치고 앞뒤 제거)가 정규화한 `evidence`를 부분 문자열로 포함한다.
4. `evidence_source`가 비어 있지 않다.
5. 선택지 4개가 앞뒤 공백을 제거한 뒤 서로 다르다.

### 5.4 순위 계산

```sql
-- 제한 시간 안에 제출한 응시만(late = false, submitted_at is not null)
select rank() over (order by score desc, elapsed asc) as rank, name, score, elapsed
from (
  select p.display_name as name, a.score,
         floor(extract(epoch from (a.submitted_at - a.started_at)))::int as elapsed
  from qz_attempts a join qz_profiles p on p.user_id = a.player_id
  where a.contest_id = $1 and a.submitted_at is not null and not a.late
) t;
```

`rank()`는 같은 값에 같은 순위를 주고 다음 순위를 건너뛴다(1, 1, 3).

## 6. 화면과 경로

| 경로 | 내용 | 주요 `data-testid` |
|---|---|---|
| `/` | 로그인 상태 표시, 대회 목록(전체, 쪽 나누기 없음), 출제자에게 대회 개최 칸 | `contest-link`, `contest-title`, `contest-starts`, `contest-ends`, `contest-save`, `logout`, `build-sha`, `submitter` |
| `/login` | 깃허브 로그인, 이메일·비밀번호 로그인. 첫 로그인 뒤 역할 선택 | `login-email`, `login-password`, `login-submit`, `login-github` |
| `/contests/[id]` | 대회 정보, 자료와 문항 입력, 초안 승인, 응시 시작, 내 답안, 순위표, 응시 목록(출제자) | `source-text`, `source-save`, `ai-draft`, `question-*`, `question-approve`, `start-attempt`, `my-answers` 계열, `leaderboard-row` 계열, `leave-count`, `result` |
| `/contests/[id]/attempt` | 응시 화면. 문항 전체를 한 화면에 표시, 이탈 횟수 안내 | `attempt-question`, `answer-choice`, `submit-answers`, `result` |

- 화면 아래의 `build-sha`와 `submitter`(`1938 박소영`)는 공통 레이아웃에 두어 모든 화면(비로그인 첫 화면 포함)에 보인다.
- 시작 전, 진행 중, 끝난 대회를 모두 목록에 보이고 상태 표시를 붙인다. 상태는 서버 시각으로 계산한다.
- 응시를 이어 풀 때는 `start-attempt`가 아닌 별도 표지 없는 「이어서 풀기」 링크를 보인다(공고 2.6.6항).
- 승인한 문항에는 `question-approve`를 두지 않고, 승인 취소는 다른 표지(`question-unapprove`)를 쓴다. 승인 조건을 못 채운 초안은 단추를 누르면 `result`에 「막힘」과 이유를 보인다.
- 정답 공개 전 `my-answer-row` 안에는 `my-choice`만 두고, 맞고 틀림을 암시하는 글자나 기호를 쓰지 않는다. 공개 뒤에는 `correct-choice`를 추가한다.

## 7. 주요 흐름

### 7.1 응시와 제출
1. 대회 화면에서 `start-attempt` → `qz_start_attempt`(응시 생성, 섞기) → 응시 화면으로 이동
2. 응시 화면은 `qz_get_attempt`로 문항을 받아 모두 표시. 새로 고침해도 같은 `layout`이라 같은 순서
3. 사용자가 고르고 `submit-answers` → `qz_submit_answers` → `result`에 「제출」 또는 「지각」
4. 제출 뒤 대회 화면에서 `qz_my_answers`로 내 점수 확인(공개 전에는 정답 정보 없음)

### 7.2 화면 이탈 기록
- `visibilitychange`(숨김)와 `window blur`를 감지한다. 한 번 떠난 뒤 돌아오기 전까지는 한 번만 센다(`away` 표지).
- 떠날 때 `qz_record_leave`를 호출한다. 응답의 횟수로 응시 화면 안내 문구를 갱신한다. 실패해도 응시를 막지 않는다.

### 7.3 AI 문항 초안
1. `ai-draft` → `POST /api/ai-draft`(대회 id, 자료 글)
2. 서버: 로그인과 setter 소유, 시작 전, 자료 길이 상한(예: 8,000자)을 확인하고 자료를 저장
3. OpenRouter 호출. 1차 `nvidia/nemotron-3-ultra-550b-a55b:free`(시간 제한 25초)가 응답하지 않거나 오류(한도 초과 포함)이면 2차 `nvidia/nemotron-3.5-super-vl:free`(25초)로 넘어감. 모델 이름은 환경 변수 `AI_MODEL_PRIMARY`, `AI_MODEL_FALLBACK`으로 바꿀 수 있고 없으면 이 기본값을 씀. 응답은 JSON 형식을 검사하고 최대 5문항만 받음
4. 각 초안을 `approved = false`, `source_kind = 'ai'`로 저장. 승인은 5.3 조건을 따로 통과해야 함
5. 두 모델 모두 호출 실패, 시간 초과, 형식 오류이면 `result`에 「실패」로 시작하는 문구를 보이고 손으로 넣는 칸을 안내함. 오류 메시지에 키나 내부 정보를 넣지 않음

### 7.4 시각 처리
- 입력 문자열에 오프셋이 없으면 `+09:00`을 붙여 `timestamptz`로 넘긴다. 서버(UTC)의 로컬 시각 해석에 기대지 않는다.
- 표시는 `Intl.DateTimeFormat`의 `timeZone: 'Asia/Seoul'`로 한다.
- 시각 판단(시작했나, 늦었나, 공개됐나)은 모두 DB의 `now()`로 한다. 브라우저 시계는 쓰지 않는다. 남은 시간 표시는 서버가 준 `deadline`과 서버 시각 차이로 계산한다(표시용일 뿐 판정에 쓰지 않음).

## 8. 요구사항 대응

| 요구사항 | 구현 위치 |
|---|---|
| R-01, R-06 | RLS(setter 소유), `qz_contests_guard`, `qz_questions_guard`, `qz_sources_guard` |
| R-02, R-03 | 서버 시각 변환, `qz_contests_guard`, check 제약 |
| R-04, R-05, R-10 | `qz_questions_guard`(5.3) |
| R-08, R-09 | `/api/ai-draft`(7.3) |
| R-11, R-12, R-17 | `qz_start_attempt`, 고유 제약 `(contest_id, player_id)` |
| R-13, R-14, R-15, R-19, R-23 | `qz_submit_answers`, `qz_limit_seconds()` |
| R-16 | `/contests/[id]/attempt` |
| R-18 | `qz_record_leave`, 7.2 |
| R-20, R-21 | `qz_my_answers`, 정답 테이블 읽기 정책 없음 |
| R-22 | `qz_leaderboard`(5.4) |
| R-24, R-25, R-27 | 인증 설정, 공통 레이아웃, 6절 표지 |
| R-26 | 화면 처리 + 같은 요청을 위 DB 규칙이 거절 |

## 9. 배포와 환경

- 배포: Vercel, 기본 브랜치 `main`으로 Production 배포. 마감 뒤에는 바꾸지 않는다.
- Supabase: 이 과제용 프로젝트 하나. 깃허브 로그인 공급자를 켜고 리다이렉트 URL에 배포 주소를 등록한다. 깃허브 OAuth App의 Client secret은 클로드와의 대화에 붙여 넣지 않고 브라우저에서 직접 Supabase에 넣는다(강의 8.5.2항).
- 채점용 계정 5개: 가입 확인 메일 없이 로그인되도록 Authentication 설정에서 이메일 확인을 끄거나 확인된 상태로 만든다. `qz_profiles`에 역할을 미리 넣는다.
- Vercel 환경 변수: `OPENROUTER_API_KEY`, `AI_MODEL_PRIMARY`와 `AI_MODEL_FALLBACK`(선택), `NEXT_PUBLIC_SUPABASE_URL`, `NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY`. 시스템 환경 변수 노출을 켜서 `NEXT_PUBLIC_VERCEL_GIT_COMMIT_SHA`를 쓴다.
- DB 정의는 마이그레이션 파일로 관리하고 마감 판을 `db/schema.sql`로 내보낸다.

## 10. 알려진 위험과 대응

- 위험: RPC 함수 하나의 실수가 정답 노출이나 조작으로 이어짐. 대응: 함수마다 직접 호출 시험(비로그인, 다른 사용자, 시각 경계)을 TEST-PLAN에 넣고 실행 결과를 증거로 남긴다.
- 위험: 클로드가 만든 정책이 규칙을 어기고도 「막았다」고 보고함. 대응: Supabase MCP로 정책을 읽고, 브라우저와 직접 요청으로 거절을 확인한다(강의 8.5.1항).
- 위험: 시간 부족. 대응: `docs/PLAN.md`에서 기본 흐름(대회 개최, 문항 승인, 응시, 제출, 순위표)을 먼저, 보안 규칙 시험을 그다음 순서로 둔다.
