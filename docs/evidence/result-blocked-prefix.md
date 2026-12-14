# 막힌 요청의 응답이 「막힘」으로 시작하는지 직접 확인 (공고 2.6.6항)

- 대상: 배포 앱 `https://quiz-contest-final-seven.vercel.app` (build-sha 86e2e2b), 2026-12-14 오후, 로그인 없이 `curl`로 보냄.
- 확인한 것: 서버가 막은 응답의 `error` 문구 첫 낱말. 응시 화면은 이 문구를 그대로 `result`에 보인다(`components/AttemptClient.tsx` 82줄, 코드로 대조함). 화면에서 보이는 모습을 이번에 새로 찍지는 않았다.
- 확인하지 않은 것: 로그인한 상태에서의 막힘(남의 응시 제출 등), 출제자 화면의 서버 동작 막힘 문구.

| 보낸 요청 | 응답 원문 | HTTP |
|---|---|---|
| `POST /api/attempt/submit` 본문 `{}` (로그인 없음) | `{"error":"막힘: 로그인이 필요함"}` | 401 |
| `POST /api/attempt/leave` 본문 `{}` (로그인 없음) | `{"error":"막힘: 로그인이 필요함"}` | 401 |
| `POST /api/attempt/submit` 본문 `not-json` (로그인 없음) | `{"error":"막힘: 로그인이 필요함"}` | 401 |
