# 공정한 온라인 퀴즈 대회 웹 앱 보고서 (초안)

> 이 파일은 초안이다. `[캡처 필요]`, `[확인 필요]` 표시는 아직 증거가 없는 곳이며, 증거를 만들기 전에는 본문에 사례로 쓰지 않는다. 최종본은 「보고서작성지침」(강맹규 원저, 신해웅 편집)에 맞춰 PDF로 만든다. 지침 PDF는 이 저장소에 없어 아직 대조하지 못했다.

**표지:** 데이터과학 미니프로젝트 기말 대체 과제 / 학번 ****1938 / 이름 박소영 / 제출일 2026-12-14
**주소:** 저장소 https://github.com/s3y2ung-beep/quiz-contest-final , 배포 https://quiz-contest-final-seven.vercel.app/

## 1. 서론

이 과제가 확인하려는 것은 두 가지다. 첫째, 공정한 퀴즈 대회라는 규칙(서버 시각, 5분 제한, 정답 공개 시각, 1회 응시, 승인 조건 4가지, 점수와 역할 불변)을 앱이 실제로 지키는가. 둘째, 클로드가 낸 결과를 그대로 믿지 않고 내가 직접 요청을 보내 확인하는가. 그래서 이 보고서는 기능 설명보다 「클로드의 보고와 실제가 달랐던 곳, 그것을 어떻게 확인하고 고쳤는가」를 중심에 둔다.

## 2. 본문

### 2.1 앱 화면의 구성

캡처(모두 `build-sha` 86e2e2b가 보임, `report/captures/`): 외부인 `outsider-home.jpg`, `outsider-leaderboard.jpg` / 출제자 `setter-contest-top.jpg`, `setter-attempts-leaderboard.jpg` / 응시자 `player-before-start.jpg`, `player-start-button.jpg`, `attempt-top.jpg`, `attempt-bottom.jpg`, `player-my-answers-top.jpg`, `player-my-answers-leaderboard.jpg`. 주의: 응시 시작 전 화면(`player-before-start`, `player-start-button`, `attempt-*`)은 캡처용 대회를 앱 화면이 아니라 SQL로 만들어(트리거는 그대로 작동) 찍은 것이다. 그 대회는 찍은 뒤 지웠다.

- 비로그인 첫 화면: 대회 목록, 순위표 열람, 로그인 단추, 화면 아래 `build-sha`와 `submitter`
- 첫 로그인 뒤 역할 선택 화면(`/welcome`): 출제자 또는 응시자를 한 번 고르면 바꿀 수 없음(`qz_profiles.role`, DB 트리거 `qz_profiles_role_lock`)
- 출제자: 대회 개최 → 자료 붙여넣기 → AI 초안 또는 손 입력 → 승인(4가지 조건) → 시작 뒤에는 모두 막힘 표시 → 응시 목록과 `leave-count`
- 응시자: 대회 화면 → 응시 시작(조건이 안 맞으면 단추를 숨기고 이유를 보여 줌) → 한 화면에 전체 문항 → 제출 → 내 답안과 점수(정답은 공개 시각 뒤) → 순위표
- 되돌아가기: 머리글의 제목 링크로 대회 목록, 새로 고침이나 재진입은 같은 응시를 이음

### 2.2 DB 설계

ER 다이어그램: `report/er-diagram.svg`(PDF에 그림으로 넣기, 렌더링 모양은 PDF로 만들 때 눈으로 확인해야 함 `[확인 필요]`). 라이브 DB 정의는 `db/schema.sql`(커밋 `86e2e2b`). 6개 표: `qz_profiles`, `qz_contests`, `qz_contest_sources`(자료를 출제자만 읽도록 분리), `qz_questions`, `qz_attempts`(`late`, `leave_count`, `layout` 추가), `qz_responses`. 접근 제한은 강의 7장(DB 트리거와 RPC)과 8장(RLS, 열 단위 권한)을 함께 쓴다. 앱에는 secret 키가 없다.

### 2.3 서브에이전트와 스킬

- 파일: `.claude/agents/security-reviewer.md`, `.claude/agents/spec-checker.md`, `.claude/skills/rule-evidence`, 커스텀 명령 `.claude/commands/rule-check.md`, `pre-commit-check.md`
- 원칙: 에이전트는 읽기 전용 점검자로만 쓰고, 지적은 내가 직접 요청을 보내 확인한 것만 받아들인다. 스킬은 증거를 남기는 절차(고치기 전 증거 → 커밋 → 고침)를 지키게 하는 데 쓴다.
- 실제 실행(2026-12-14 오후, 이 세션):

| 에이전트 | 맡긴 일 | 지적 | 받아들였나 | 근거 |
|---|---|---|---|---|
| security-reviewer | 접근 정책, RPC, 서버 코드 점검 | 확신하는 문제 0건, 「의심」 10건. B1(승인 뒤 자료 변경), B4(트리거 함수 직접 호출) 등 | B1만 받아들임 | B1은 배포 앱에 요청을 보내 재현(`docs/evidence/b1-source-change-after-approval.md`, 커밋 `65880bf`). B4는 anon 키로 4개 함수를 호출했더니 모두 HTTP 404라서 문제 아님 |
| spec-checker | 공고 2.6절 표지와 규칙 대조 | 대부분 충족, `result` 문구 일부(저장:, 오류:)가 네 낱말이 아니라는 지적 | 받아들이지 않음 | 공고 원문에서 네 낱말은 해당 상황의 결과 표시 규칙이고 저장 안내 문구에 대한 규칙이 아니라고 판단. 공고 2.6.6항 원문을 PDF 텍스트에서 다시 읽어 확인함: 네 결과(제출, 지각, 막힘, 실패)만 첫 낱말을 보고 「저장:」, 「오류:」는 채점 대상이 아님. 코드(`components/AttemptClient.tsx`, `lib/flash.ts`, `app/actions.ts`)를 읽어 대조했고 배포 앱에서 따로 시험하지는 않음 |

- 한계: spec-checker는 공고 PDF를 열지 못했다고 보고했다. 그래서 표지 이름의 공고 원문 대조는 내가 PDF 텍스트를 추출해 직접 했다(2.6절 점검 코드를 로그인 전, 출제자, 응시자 화면에서 실행).
- `rule-check` 명령은 2026-12-14 오후 이 세션에서 한 번 호출했다(규칙: 역할은 바꿀 수 없다, 결과 「막힘」, `docs/evidence/rule-check-role-change.md`). 막은 곳이 트리거가 아니라 표 권한이라는 한계도 증거에 적었다. `rule-evidence` 스킬은 호출하지 않았다(B1을 다룰 때도 쓰지 않았고 증거 파일은 내가 직접 만들었다).
- security-reviewer의 의심 가운데 B2, B3도 직접 확인했다(`docs/evidence/b2-b3-check.md`). 앱의 API가 아니라 DB 안에서 출제자의 로그인을 흉내 낸 요청이라는 한계가 있고, 둘 다 막힘이었다. B5~B10은 확인하지 않았다.

### 2.4 MCP 대화 화면 3가지

1. Playwright MCP로 배포 앱 기능을 시험한 대화 화면: 비로그인 첫 화면(대회 목록, build-sha, submitter), 외부인의 순위표 열람, 깃허브 로그인 단추의 github.com 이동과 `/auth/callback` 복귀, 비로그인의 `/attempt` 접근이 `/login`으로 보내지는 것 4가지를 확인했다. 캡처: `report/captures/mcp-playwright-1-request.png`(요청 문장, 세션 제목 「Supabase MCP 등록 여부」, 「1시간 전」 표시), `mcp-playwright-2-calls.png`(펼친 Playwright 호출 줄: Navigate to a URL, Page snapshot, Evaluate JavaScript, Click, List network requests). 같은 세션의 1단계 결과는 「login-github가 첫 화면에 없다」였고(공고 2.6.1은 로그인 칸이 `/login`에 있어도 된다고 함), 코드는 고치지 않았다.
2. Supabase MCP로 접근 설정을 확인한 화면(읽기 전용): 6개 표의 RLS 켜짐, 정책 6개, 표 권한, anon이 부를 수 있는 함수. 결과가 `db/schema.sql`과 일치했다.
3. Supabase MCP로 접근 설정을 바꾼 화면: `qz_responses`에 시험용 정책 `qz_tmp_test`(`for select to authenticated using (false)`)를 만들고, 확인한 뒤 지우고, 정책 목록이 다시 비어 있음(`[]`)을 확인했다(`execute_sql`, 마이그레이션 이력에는 남지 않음). 이어서 출제자 계정으로 `qz_responses`, `qz_attempts` 조회와 `qz_responses` 추가 요청을 보내 모두 HTTP 403(`permission denied`)을 확인했다. 이 403은 표 권한 때문이라 정책 제거 자체의 증거는 아니며 정책 제거는 `pg_policies` 조회 결과로 확인했다.
4. 이 세션이 직접 한 DB 작업은 읽기 조회, 마이그레이션 002 적용 확인, 시험 데이터 삽입과 삭제(`execute_sql`)다. 스키마(`db/schema.sql`)는 마이그레이션 002 이후 바뀌지 않았다.

### 2.5 클로드의 결과가 실제와 달랐던 곳

**사례 1. 승인한 문항이 있는데 자료를 바꾸면 근거 검사가 무력해짐 (확인된 1건)**

- 무엇이 틀렸나: 마이그레이션 `001_init.sql`의 `qz_sources_guard`가 자료 변경 때 이미 승인한 문항의 근거를 다시 보지 않았다. 클로드는 승인 조건 4가지를 DB에서 강제했다고 보고했지만, 승인한 뒤 자료를 바꾸면 규칙 「근거 문장이 대회 자료에 그대로 있어야 함」이 깨졌다. 위치: `db/migrations/001_init.sql`의 `qz_sources_guard` 함수(현재 `db/schema.sql` 547~573줄에 고친 본문).
- 가. 클로드가 틀렸다는 증거: 틀린 판이 들어 있는 커밋 `39103bc`. 규칙을 클로드에게 알린 곳: 커밋 `caddec6`의 공고 2.5절 3번(승인 조건 4가지, 「모든 문항은 출제자가 준 자료에서 그대로 따온 근거 문장」 불릿)과 `08fd5d5`의 CLAUDE.md 규칙 7번. 둘 다 코드(`39103bc`)보다 앞선다.
- 나. 직접 확인한 증거(고치기 전): `docs/evidence/b1-source-change-after-approval.md`(커밋 `65880bf`). 배포 앱(`build-sha` 0278246)에 출제자 세션으로 보낸 PostgREST 요청 8개의 원문. 5번 요청(자료 변경)이 HTTP 200으로 통과하고 6번 조회에서 `approved: true`가 그대로 남음. 주의: 증거 파일에는 `build-sha`가 텍스트로 적혀 있을 뿐 화면 캡처는 없다. 공고 3.3절 5번 나.는 「배포 앱 화면: build-sha가 함께 보이는 캡처」를 예로 드므로 `[캡처 필요: 같은 요청을 개발자 도구 콘솔에서 보내고 build-sha가 보이게 찍기]`.
- 나-2. 대화기록 증거(고치기 전): 세션 이름 「데이터과학 미니프로젝트 기말 과제 공고」, 세션 ID `8032a168-ff11-42ae-a19b-c0cf3ed45176`, 2026-12-14 15:51 KST(06:51:23Z). 이어받은 세션 `6d9f85d9-c061-429a-a404-9264377acf5a`에도 같은 기록이 같은 시각으로 있다. 캡처: 요청 코드(`images/27.png`, `29.png`)와 응답(`30.png`, `31.png`: `change source to B` 200, `after` 200 `approved: true`). 두 세션 모두 대화기록으로 제출한다. 사이드바에는 이 세션이 제목 하나(「데이터과학 미니프로젝트 기말 과제 공고」)로만 보인다. 대화기록 파일이 이어받을 때 둘(`8032a168…`, `6d9f85d9…`)로 나뉜 것으로 보이며 이는 추정이다(앱의 세션 목록에 `6d9f85d9…` 세션이 따로 없고, 두 기록에 같은 시각의 B1 재현 줄이 있다는 근거). `[확인 필요: 내보낸 zip에 두 기록이 모두 들어 있는지]`
- 다. 고친 증거: 커밋 `7c8d54c`(`db/migrations/002_source_guard_approved.sql`), 적용 뒤 재확인 `docs/evidence/b1-source-change-after-fix.md`(커밋 `d02bcf6`). 같은 5번 요청이 HTTP 400 `막힘: 승인한 문항의 근거 문장이 새 자료에 없음…`으로 바뀜.
- 한계(솔직하게): 이 허점은 서브에이전트가 코드를 읽고 의심한 것을 내가 재현했다. 클로드가 「확인했다」고 거짓 보고한 사례는 아니다. 「허점을 스스로 찾아 막은 것」에 해당한다. 002 적용은 다른 세션에서 한 것이라 해당 세션의 대화기록도 제출해야 한다.

**사례 후보(증거가 모이기 전에는 쓰지 않음)**

- 폴더를 옮길 때 `.git`이 따라갈 것이라고 클로드가 말했으나 실제로는 복사되지 않아 `.git`을 다시 만들었다(이 세션 초반). 클로드의 말이 실제 동작과 달랐던 사례다. 쓰려면 대화기록의 그 응답과 시각을 찾아 `[확인 필요]`. 규칙 위반 사례가 아니라서 「알린 곳」은 필요 없다.
- 「새로 고침해도 화면이 안 바뀐다」는 내 오진은 재시험으로 오진임을 확인해 사례에서 뺐다. 오진을 버리고 결과를 기록하지 않은 것은 올바른 처리였다.

### 2.6 깃허브 로그인

- 설정 과정: GitHub OAuth App 생성 → Supabase Authentication에 GitHub 제공자 등록(콜백 URL `https://qzbtekjdkudxzkguhoez.supabase.co/auth/v1/callback`) → 배포 주소를 Supabase Site URL, Redirect URLs, GitHub OAuth App Homepage URL에 등록. 흐름: `signInWithOAuth` → GitHub → `/auth/callback` → `/welcome`.
- 설정 캡처(client secret은 가림): `github-setup-1-oauth-app-top.jpg`, `github-setup-2-homepage-callback.jpg`(Homepage URL과 Redirect URI), `github-setup-3-supabase-provider.jpg`(Client ID가 두 곳에서 같고 콜백 주소가 서로 맞물림).
- 사용 화면 캡처: `github-1-app-login-page.jpg`, `github-2-github-signin.jpg`, `github-3-logged-in-app.jpg`(헤더 `s3y2ung-beep (응시자)`). `[캡처 필요: GitHub 승인(Authorize) 화면과 역할 선택 화면. 이미 가입된 계정이라 이번에 재현하지 못함. 처음 로그인 때의 캡처가 있으면 사용]`
- 실제로 겪은 일: 첫 시도에서 GitHub의 「unicorn」 오류 화면이 떴고 재시도하니 로그인됐다. githubstatus는 정상이었고 원인은 확인하지 못했다.

### 2.7 시험 결과 요약(직접 실행)

- 비로그인 직접 요청 18건: `docs/evidence/anon-direct-requests.txt` (401 15건, 200 3건=대회 목록, 순위표, 대회 상태)
- 로그인 상태 규칙 시험 47건 PASS, 0건 FAIL: `docs/evidence/auth-rule-tests.txt`
- 화면 시험: 배포 앱에서 5문항 대회를 개최, 승인, 응시, 제출(4점), 순위표, 출제자의 `leave-count`까지 확인
- 시험하지 못한 것: 동점(1, 1, 3), 대회 종료 뒤 새 응시, 두 번째 출제자의 접근, 정답 공개 시각 뒤 화면, AI 실패 화면, 채점용 계정 5개로의 실행(이 세션은 하지 않음. 사용자가 다른 크롬에서 다섯 계정으로 로그인해 화면이 넘어가지 않는 곳이 없는지, 역할이 다른 계정에 같은 화면이 겹쳐 보이지 않는지 확인했다고 알려 줌. 이 세션은 그 화면을 보지 못했고 캡처도 받지 못했으므로 사용자 보고로만 적음)

### 2.8 마감까지 해결하지 못한 문제와 원인

| 문제 | 원인 |
|---|---|
| 서버 동작이 화면에 반영되기까지 약 4초 | 확인하지 못함. Vercel 함수와 Supabase의 지역이 다른 것이 의심되나 측정하지 않았다 |
| 시험 계정을 대시보드에서 지울 때 「Database error deleting user」 | 원인 확인함: `qz_contests.setter_id`, `qz_attempts.player_id`의 외래 키에 연쇄 삭제가 없고, 문항 가드 트리거가 시작 뒤 삭제를 막음. 설계상 약점이며 고치지 않았다 |
| 시험 데이터 정리가 대시보드에서 막힘 | 해결함: 시험 대회 5개와 시험 계정 3개를 `execute_sql` 한 트랜잭션에서 지웠다(시작 뒤 삭제를 가드가 막으므로 그 트랜잭션에서만 `session_replication_role = replica`, 연쇄 삭제가 꺼지므로 응답, 응시, 문항, 자료, 대회 순으로 직접 삭제). 뒤에 대회, 문항, 응시, 응답 0개, 계정과 프로필 6개씩(채점용 5개와 본인), 가드 트리거 4개 켜짐을 조회로 확인했다. 따라서 증거 파일에 적힌 시험 대회 id들은 지금 DB에 없다 |
| `result`가 URL의 `?r=` 값을 그대로 보여 줌 | 서버가 만든 문구인지 구분하지 않음. 규칙 위반은 아니지만 위조 가능. 고치지 않았다 |
| 역할 선택 화면에 `data-testid` 없음 | 공고가 요구하는지 확인하지 못함 |
| 대회 목록 최대 1000개 | 공고 2.6.1은 한도가 없다고 보는데 코드에 `.limit(1000)`이 있음. 현실적 영향은 없다고 판단했으나 시험하지 않았다 |

## 3. 결론 [마감 직전에 쓴다]

본문의 사건과 이어서 쓸 것: (1) 서브에이전트가 「의심」으로 올린 10건 중 실제 허점은 1건이었고, 코드를 읽은 판정만으로는 알 수 없어 요청을 보내 확인했다는 점, (2) 클로드가 「DB에서 강제했다」고 한 승인 조건 하나가 승인 뒤 자료 변경 경로로 비어 있었다는 점, (3) 확인하지 못한 것을 확인했다고 쓰지 않기로 한 다짐. 배운 점과 느낀 점은 내 말로 써야 하므로 여기에 미리 쓰지 않는다.
