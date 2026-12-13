import { redirect } from 'next/navigation'

// 결과 문구를 ?r= 로 실어 보내고 화면의 result 칸에 보여 줌.
export function go(path: string, msg: string): never {
  const sep = path.includes('?') ? '&' : '?'
  redirect(`${path}${sep}r=${encodeURIComponent(msg)}`)
}

// DB 오류를 사용자에게 보여 줄 문구로 바꿈. 내부 정보는 내보내지 않음.
export function friendly(message?: string | null): string {
  const m = message ?? ''
  if (m.startsWith('막힘')) return m
  if (/qz_contests_length/.test(m)) return '막힘: 대회 길이는 6분 이상 24시간 이하여야 함'
  if (/row-level security|permission denied|not allowed/i.test(m)) return '막힘: 권한이 없음'
  if (/qz_attempts_once|duplicate key/i.test(m)) return '막힘: 이미 있음'
  return '막힘: 요청을 처리하지 못함'
}

export const isUuid = (s: string) =>
  /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(s)
