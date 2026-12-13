#!/bin/bash
# 커밋 전 비밀 값 검사 (CLAUDE.md 「보안 규칙」, 공고 3.2절 3번)
# 스테이징된 파일만 검사하고, 걸리면 커밋을 막음(종료 코드 1).
# 걸린 값 자체는 출력하지 않고 파일, 줄 번호, 종류만 출력함.
#
# 설치: cp .claude/hooks/pre-commit-secrets.sh .git/hooks/pre-commit
# 선택: .git/qz-denylist 파일(추적되지 않음)에 막을 문자열을 한 줄에 하나씩 적으면 그 문자열도 막음.

fail=0
files=$(git -c core.quotepath=off diff --cached --name-only --diff-filter=ACM)

names=(
  'OpenRouter 키 형식'
  'Supabase secret 키 형식'
  'JWT 형식 키(service_role 등)'
  'DB 접속 문자열의 비밀번호'
  '비밀 변수에 값을 넣은 줄'
)
patterns=(
  'sk-or-[A-Za-z0-9_-]{16,}'
  'sb_secret_[A-Za-z0-9_-]{8,}'
  'eyJ[A-Za-z0-9_-]{15,}\.[A-Za-z0-9_-]{15,}\.[A-Za-z0-9_-]{10,}'
  'postgres(ql)?://[^:@/ ]+:[^@ ]+@'
  '(OPENROUTER_API_KEY|SERVICE_ROLE_KEY|DATABASE_URL|DB_PASSWORD|SECRET_KEY)[[:space:]]*[:=][[:space:]]*["'"'"']?[A-Za-z0-9_./:@-]{8,}'
)

while IFS= read -r f; do
  [ -z "$f" ] && continue
  base=$(basename "$f")
  case "$base" in
    .env.example) ;;
    .env|.env.*)
      echo "차단: 환경 변수 파일이 스테이징됨: $f"; fail=1; continue ;;
  esac
  for i in "${!patterns[@]}"; do
    hits=$(git show ":$f" | grep -InE -- "${patterns[$i]}" | cut -d: -f1 | tr '\n' ' ')
    if [ -n "$hits" ]; then
      echo "차단: $f 의 ${hits}줄에 ${names[$i]}이(가) 있음"; fail=1
    fi
  done
  if [ -f .git/qz-denylist ]; then
    hits=$(git show ":$f" | grep -InF -f .git/qz-denylist | cut -d: -f1 | tr '\n' ' ')
    if [ -n "$hits" ]; then
      echo "차단: $f 의 ${hits}줄에 .git/qz-denylist의 문자열이 있음"; fail=1
    fi
  fi
done <<< "$files"

if [ "$fail" -ne 0 ]; then
  echo "커밋을 막았음. 해당 값을 지우고 다시 git add 한 뒤 커밋할 것."
  exit 1
fi
echo "비밀 값 검사 통과(스테이징 파일 $(printf '%s\n' "$files" | grep -c .)개)"
exit 0
