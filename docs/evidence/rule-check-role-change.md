# rule-check: 역할은 처음 정한 뒤 바꿀 수 없다 (공고 2.1절, 2.3절 5번, PRD R-23, S-10)

실행: 2026-12-14 오후, `/rule-check` 명령(`.claude/commands/rule-check.md`)을 이 세션에서 처음 호출함. 인자 없이 호출되어 규칙은 내가 골랐다(데이터 없이도 시험할 수 있는 규칙).

## 1. 규칙 원문

- 공고 2.1절: 「사용자의 역할(출제자 또는 응시자)은 처음 정한 뒤에는 바꿀 수 없어야 함」
- 공고 2.3절 5번: 「누구도 남의 답안, 점수, 역할을 변경할 수 없고, 자기 것도 마찬가지임 … 점수와 역할은 제출 전이든 후든 바꿀 수 없음」
- PRD: R-23(점수, 역할, 제출한 답안은 누구도 바꿀 수 없다), S-10(역할을 바꾸는 요청과 다른 사용자의 `qz_profiles` 행을 바꾸는 요청이 막힌다)

## 2. 규칙을 어기려는 요청

- A. 응시자가 자기 `qz_profiles.role`을 `setter`로 PATCH
- B. 같은 행을 `role = setter`로 upsert(`POST` + `resolution=merge-duplicates`)
- C. 다른 사용자(출제자1)의 `role`을 PATCH

## 3. 보낸 방법

배포 앱(`build-sha` 61b6f09, 코드는 39103bc와 같음)에 응시자 계정 `s3y2ung-beep`으로 깃허브 로그인한 브라우저 안에서, 그 로그인 세션의 토큰과 공개(publishable) 키로 Supabase REST(`/rest/v1/qz_profiles`)를 직접 호출함. 토큰은 출력하지 않았고 아래에서 내 사용자 id는 `<내 id>`로 바꿔 적음. 보낸 요청은 아래 6개가 전부다.

## 4. 요청과 응답 원문

| 요청 | HTTP | 응답 |
|---|---|---|
| 0 `GET /qz_profiles?select=display_name,role&user_id=eq.<내 id>` (시험 전) | 200 | `[{"display_name":"s3y2ung-beep","role":"player"}]` |
| A `PATCH /qz_profiles?user_id=eq.<내 id>` 본문 `{"role":"setter"}` | 403 | `{"code":"42501",…,"message":"permission denied for table qz_profiles"}` |
| B `POST /qz_profiles?on_conflict=user_id` 본문 `{"user_id":"<내 id>","display_name":"x","role":"setter"}` | 403 | `{"code":"42501",…,"message":"permission denied for table qz_profiles"}` |
| C `PATCH /qz_profiles?user_id=eq.af120277-1713-4aab-b5b8-344b8ef0f446` 본문 `{"role":"player"}` | 403 | `{"code":"42501",…,"message":"permission denied for table qz_profiles"}` |
| D `GET` 내 행 (시험 뒤) | 200 | `[{"display_name":"s3y2ung-beep","role":"player"}]` |
| E `GET` 출제자1의 행 (시험 뒤) | 200 | `[]` (다른 사람의 행은 보이지 않음) |

(응답의 `hint`는 PostgREST가 붙인 안내문이라 생략함. 원문은 `"Grant the required privileges … GRANT UPDATE ON public.qz_profiles TO authenticated;"`.)

## 5. 판정: 막힘

- 세 요청 모두 HTTP 403이고, 시험 뒤에도 내 역할은 `player`로 그대로다(D).
- 한계(솔직하게):
  - 막은 곳은 DB 트리거 `qz_profiles_role_lock`이 아니라 표 권한이다. `authenticated`에게 `qz_profiles`의 UPDATE 권한이 없어 요청이 트리거에 닿기 전에 거절됐다. 트리거 자체는 이 시험으로 확인하지 못했다.
  - C는 상대 행이 RLS 때문에 내게 보이지 않아(E의 `[]`), 「남의 행이라서」와 「권한이 없어서」를 이 응답만으로 구분할 수 없다.
  - 출제자 계정으로는 보내지 않았다. 출제자 계정에서의 결과는 이 시험으로 알 수 없다(기존 `docs/evidence/auth-rule-tests.txt`에 역할 변경 시험이 있는지는 이번에 다시 읽지 않았다).
