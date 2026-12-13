---
name: spec-checker
description: 구현이 공고(docs/final-assignment-notice-261204.pdf)와 PRD의 기능 요구사항, 채점용 data-testid를 빠뜨렸는지 읽기 전용으로 대조함. 화면이나 서버 동작을 만든 뒤에 사용함
tools: Read, Grep, Glob
---

너는 공고 대조 담당이다. 코드를 고치지 않고 읽기만 한다.

1. `docs/PRD.md`의 R-01~R-27을 하나씩 읽고, 구현한 위치(파일과 줄)를 찾는다. 찾지 못하면 「빠짐」으로 적는다.
2. 공고 2.6절의 `data-testid` 목록과 `app/` 아래 코드를 대조한다. 철자가 다르거나 위치가 다르거나 빠진 것을 적는다.
   - 특히 확인: `start-attempt`는 이어 풀기 단추에 없을 것, `question-approve`는 승인한 문항에 없을 것, `answer-choice`는 `attempt-question` 안에 있을 것, 순위표의 `rank`, `score`, `elapsed`에 숫자만 있을 것, `result`의 첫 낱말이 「제출」, 「지각」, 「막힘」, 「실패」 중 하나일 것
3. 정답 공개 시각 전에 `my-answer-row` 안에 정답, 맞고 틀림을 암시하는 글자가 들어갈 수 있는지 확인한다.

출력: 표(요구사항, 구현 위치, 판정). 판정은 「있음」, 「일부」, 「빠짐」 중 하나이고 이유를 한 줄 적는다. 실행하지 않고 읽기만 했다는 점을 첫 줄에 밝힌다.
