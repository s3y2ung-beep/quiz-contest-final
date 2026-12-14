# 공정한 온라인 퀴즈 대회 웹 앱

데이터과학 미니프로젝트 기말 대체 과제. 출제자가 퀴즈 대회를 열고, 응시자가 제한 시간(5분) 안에 풀고, 앱이 순위표를 보여 준다.

- 앱 주소: https://quiz-contest-final-seven.vercel.app/
- 제출자: 1938 박소영
- 저장소: https://github.com/s3y2ung-beep/quiz-contest-final

> 상태 표시: 이 README는 설계(`docs/DESIGN.md`) 기준으로 쓴 것이다. 구현이 끝나기 전의 문장은 구현 결과와 다를 수 있으므로 마감 전에 다시 확인한다.

## 쓰는 법

### 외부인(로그인 안 함)
1. 첫 화면의 대회 목록에서 대회 링크를 눌러 대회 화면으로 간다.
2. 대회 화면에서 순위표를 본다.
3. 로그인하면 응시자나 출제자로 쓸 수 있다.

### 응시자(player)
1. 로그인한다(깃허브 로그인 또는 이메일·비밀번호). 처음이면 역할을 「응시자」로 고른다. 한 번 고르면 바꿀 수 없다.
2. 진행 중인 대회 화면에서 응시를 시작한다. 제한 시간은 시작부터 5분이고, 새로 고침해도 같은 응시가 이어진다.
3. 답을 고르고 제출한다. 제출 뒤 내 점수를 보고, 정답 공개 시각(종료 시각 + 5분) 뒤에 내 답안과 정답을 함께 본다.

### 출제자(setter)
1. 로그인하고 처음이면 역할을 「출제자」로 고른다.
2. 첫 화면에서 대회를 개최한다(이름, 시작 시각, 종료 시각). 대회 화면에서 자료를 붙여 넣고, 문항을 직접 넣거나 AI 초안을 만든다.
3. 초안마다 판단 기준, 근거 문장, 근거의 출처를 채워 승인한다. 승인한 문항이 5~20개여야 응시를 시작할 수 있다. 응시 목록에서 응시마다 화면을 벗어난 횟수를 본다. 대회 시작 뒤에는 문항과 시각을 고칠 수 없다.

시각은 한국 시각(Asia/Seoul)으로 입력한다.

## 접근 제한 방식

**강의 7장 방식과 8장 방식을 함께 쓴다.**

- 8장 방식(Supabase 로그인과 RLS): 모든 `qz_` 테이블에 RLS를 켜고 기본 거부로 시작한다. 정답이 든 문항과 자료는 그 대회의 출제자만 읽는다. 응시와 응답 테이블은 직접 접근을 막고 DB 함수로만 접근한다.
- 7장 방식(서버 코드가 선별): Next.js 서버가 로그인과 입력을 확인하고 화면에 필요한 데이터만 내려보낸다. AI 호출(OpenRouter)은 서버에서만 하고 키는 서버 환경 변수에만 둔다.
- 서버 시각 판단, 섞기, 채점, 승인 조건 검사는 DB의 트리거와 함수가 한다. secret 키(service_role)는 앱에서 쓰지 않는다.

## 바뀐 DB 구조 (공고 2.7.3항 목록 대비)

공고 목록의 테이블과 열 이름은 그대로 쓰고, 아래를 더했다.

| 테이블 | 더한 것 |
|---|---|
| `qz_contest_sources` (새 테이블) | `contest_id`, `source_text`: 대회의 자료. 출제자만 읽도록 `qz_contests`와 분리함 |
| `qz_questions` | `criterion`(판단 기준), `evidence`(근거 문장), `evidence_source`(근거의 출처), `source_kind`(`manual` 또는 `ai`), `created_at` |
| `qz_attempts` | `late`(지각 여부), `leave_count`(화면 이탈 횟수), `layout`(섞은 문항과 선택지 순서) |
| `qz_contests` | `created_at` |

`qz_profiles.role`은 그대로 `qz_profiles`에 있다. 마감 판의 전체 DB 정의는 `db/schema.sql`에 있다(마감 전에 내보냄).

## 단계별 문서 경로 (기본 경로)

- PRD: `docs/PRD.md`
- 설계: `docs/DESIGN.md`
- 구현 계획: `docs/PLAN.md`
- 시험 계획: `docs/TEST-PLAN.md`
- 커스텀 명령어: `.claude/commands/rule-check.md`
- 서브에이전트: `.claude/agents/`, 스킬: `.claude/skills/`
- 공고: `docs/final-assignment-notice-261204.pdf`

## 개발 환경 변수

`.env.example`을 참고해 `.env.local`을 만든다(커밋하지 않음): `NEXT_PUBLIC_SUPABASE_URL`, `NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY`, `OPENROUTER_API_KEY`, 선택으로 `AI_MODEL_PRIMARY`, `AI_MODEL_FALLBACK`.
