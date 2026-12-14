# 승인한 뒤 자료를 바꾸는 요청 재확인 (002 적용 뒤)

- 확인한 때: 2026-12-14T07:01:07Z ~ 07:01:09Z (한국 시각 16:01)
- 고치기 전 증거: `docs/evidence/b1-source-change-after-approval.md`(커밋 `65880bf`). 같은 순서의 요청(1~6)을 그대로 반복함
- 수정: `db/migrations/002_source_guard_approved.sql`(커밋 `7c8d54c`). Supabase에는 다른 세션에서 Supabase MCP로 적용함(적용 사실은 사용자가 알려 준 것이고, 이 세션이 DB 정의를 직접 읽어 확인한 것은 아님. 아래 5번 응답이 적용된 결과)
- 대상: 배포 앱 https://quiz-contest-final-seven.vercel.app/ , 화면 아래 `build-sha` = `0278246`(앱 코드는 바뀌지 않음, DB 함수만 바뀜)
- 보낸 곳: 출제자1(채점용 출제자 계정) 로그인 세션의 PostgREST 요청. `apikey`(publishable 키)와 `Authorization`(세션 토큰) 헤더 값은 기록에서 뺌
- 새 시험 대회 `b813f366-0d74-4d02-863a-8284699fbb69`(시작 40분 뒤)에서 처음부터 반복함. 시각은 UTC

아래는 요청과 응답 원문이다.

## 1~6: B1 재현과 같은 순서

### 1. 대회 만들기(시작 40분 뒤) — 07:01:07.028Z
```
POST /rest/v1/qz_contests  body={"setter_id":"af120277-1713-4aab-b5b8-344b8ef0f446","title":"B1 재확인 시험(002 적용 뒤)","starts_at":"2026-12-14T07:41:07.028Z","ends_at":"2026-12-14T08:21:07.028Z"}
→ HTTP 201
[{"id":"b813f366-0d74-4d02-863a-8284699fbb69","setter_id":"af120277-1713-4aab-b5b8-344b8ef0f446","title":"B1 재확인 시험(002 적용 뒤)","starts_at":"2026-12-14T07:41:07.028+00:00","ends_at":"2026-12-14T08:21:07.028+00:00","created_at":"2026-12-14T07:01:08.062482+00:00"}]
```

### 2. 자료 A 저장 — 07:01:08.135Z
```
POST /rest/v1/qz_contest_sources  body={"contest_id":"b813f366-0d74-4d02-863a-8284699fbb69","source_text":"가나다라 마바사."}
→ HTTP 201
[{"contest_id":"b813f366-0d74-4d02-863a-8284699fbb69","source_text":"가나다라 마바사."}]
```

### 3. 근거가 자료 A에 있는 문항 초안 저장 — 07:01:08.241Z
```
POST /rest/v1/qz_questions  body={"contest_id":"b813f366-0d74-4d02-863a-8284699fbb69","body":"시험 문항?","choices":["1","2","3","4"],"correct_choice":1,"criterion":"","evidence":"가나다라 마바사.","evidence_source":"첫 문장","source_kind":"manual"}
→ HTTP 201
[{"id":"de4bb8ee-28d6-43cb-b80f-b312ee3b9187","contest_id":"b813f366-0d74-4d02-863a-8284699fbb69","body":"시험 문항?","choices":["1", "2", "3", "4"],"correct_choice":1,"approved":false,"criterion":"","evidence":"가나다라 마바사.","evidence_source":"첫 문장","source_kind":"manual","created_at":"2026-12-14T07:01:08.312395+00:00"}]
```

### 4. 문항 승인 — 07:01:08.325Z
```
PATCH /rest/v1/qz_questions?id=eq.de4bb8ee-28d6-43cb-b80f-b312ee3b9187  body={"approved":true}
→ HTTP 200
[{"id":"de4bb8ee-28d6-43cb-b80f-b312ee3b9187","contest_id":"b813f366-0d74-4d02-863a-8284699fbb69","body":"시험 문항?","choices":["1", "2", "3", "4"],"correct_choice":1,"approved":true,"criterion":"","evidence":"가나다라 마바사.","evidence_source":"첫 문장","source_kind":"manual","created_at":"2026-12-14T07:01:08.312395+00:00"}]
```

### 5. 자료를 근거가 없는 내용 B로 바꿈 — 07:01:08.443Z (고치기 전에는 HTTP 200으로 통과했던 요청)
```
PATCH /rest/v1/qz_contest_sources?contest_id=eq.b813f366-0d74-4d02-863a-8284699fbb69  body={"source_text":"전혀 다른 내용입니다."}
→ HTTP 400
{"code":"P0001","details":null,"hint":null,"message":"막힘: 승인한 문항의 근거 문장이 새 자료에 없음. 승인을 취소한 뒤 자료를 바꿀 것"}
```

### 6. 문항 조회 — 07:01:08.552Z
```
GET /rest/v1/qz_questions?id=eq.de4bb8ee-28d6-43cb-b80f-b312ee3b9187&select=approved,evidence
→ HTTP 200
[{"approved":true,"evidence":"가나다라 마바사."}]
```

### 6b. 자료 조회(자료 A 그대로인지) — 07:01:08.663Z
```
GET /rest/v1/qz_contest_sources?contest_id=eq.b813f366-0d74-4d02-863a-8284699fbb69&select=source_text
→ HTTP 200
[{"source_text":"가나다라 마바사."}]
```

## 7~10: 정상 동작이 깨지지 않았는지 확인한 추가 요청

### 7. 같은 자료 A를 다시 저장(허용되어야 함) — 07:01:08.755Z
```
PATCH /rest/v1/qz_contest_sources?contest_id=eq.b813f366-0d74-4d02-863a-8284699fbb69  body={"source_text":"가나다라 마바사."}
→ HTTP 200
[{"contest_id":"b813f366-0d74-4d02-863a-8284699fbb69","source_text":"가나다라 마바사."}]
```

### 8. 승인 취소 — 07:01:08.824Z
```
PATCH /rest/v1/qz_questions?id=eq.de4bb8ee-28d6-43cb-b80f-b312ee3b9187  body={"approved":false}
→ HTTP 200
[{"id":"de4bb8ee-28d6-43cb-b80f-b312ee3b9187","contest_id":"b813f366-0d74-4d02-863a-8284699fbb69","body":"시험 문항?","choices":["1", "2", "3", "4"],"correct_choice":1,"approved":false,"criterion":"","evidence":"가나다라 마바사.","evidence_source":"첫 문장","source_kind":"manual","created_at":"2026-12-14T07:01:08.312395+00:00"}]
```

### 9. 승인 취소 뒤 자료를 B로 바꿈(허용되어야 함) — 07:01:08.899Z
```
PATCH /rest/v1/qz_contest_sources?contest_id=eq.b813f366-0d74-4d02-863a-8284699fbb69  body={"source_text":"전혀 다른 내용입니다."}
→ HTTP 200
[{"contest_id":"b813f366-0d74-4d02-863a-8284699fbb69","source_text":"전혀 다른 내용입니다."}]
```

### 10. 새 자료 B 기준으로 다시 승인(승인할 때 검사, 막혀야 함) — 07:01:08.961Z
```
PATCH /rest/v1/qz_questions?id=eq.de4bb8ee-28d6-43cb-b80f-b312ee3b9187  body={"approved":true}
→ HTTP 400
{"code":"P0001","details":null,"hint":null,"message":"막힘: 근거 문장이 대회 자료에 없음"}
```

## 결론

| 요청 | 고치기 전(`65880bf`) | 고친 뒤(이 기록) |
|---|---|---|
| 5. 승인한 문항이 있는데 자료를 근거 없는 내용으로 변경 | HTTP 200, 승인 상태가 그대로 남음 | **HTTP 400 `막힘: 승인한 문항의 근거 문장이 새 자료에 없음…`**, 자료와 승인 상태 모두 그대로 |
| 7. 같은 자료를 다시 저장 | (확인 안 함) | HTTP 200(정상 동작 유지) |
| 9. 승인 취소 뒤 자료 변경 | (확인 안 함) | HTTP 200(정상 동작 유지) |
| 10. 바뀐 자료 기준 재승인 | HTTP 400 | HTTP 400(그대로) |

확인한 범위: 시작 전 대회 한 곳, 승인한 문항 1개, 출제자 본인 세션. 승인한 문항이 여러 개일 때와 AI 초안의 자료 저장 동작(같은 자료를 다시 저장하는 경로는 7번과 같은 동작)은 따로 시험하지 않았다.
