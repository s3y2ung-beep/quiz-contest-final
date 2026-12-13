// 시각 입력은 한국 시각(Asia/Seoul, +09:00)으로 읽음(공고 2.6.10항).
// Vercel 서버는 UTC이므로 서버의 로컬 시간대에 기대지 않고 오프셋을 직접 붙임.
export function parseKst(input: string): string | null {
  const s = input.trim()
  let iso: string
  if (/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}$/.test(s)) iso = `${s}:00+09:00`
  else if (/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}$/.test(s)) iso = `${s}+09:00`
  else if (/^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}(:\d{2}(\.\d+)?)?(Z|[+-]\d{2}:\d{2})$/.test(s)) iso = s
  else return null
  const d = new Date(iso)
  return Number.isNaN(d.getTime()) ? null : d.toISOString()
}

const fmt = new Intl.DateTimeFormat('ko-KR', {
  timeZone: 'Asia/Seoul',
  year: 'numeric',
  month: '2-digit',
  day: '2-digit',
  hour: '2-digit',
  minute: '2-digit',
  hour12: false,
})

export function fmtKst(iso: string): string {
  return fmt.format(new Date(iso)) + ' (KST)'
}

// 정답 공개 시각 = 종료 시각 + 제한 시간(DB의 qz_limit_seconds()와 같은 300초)
export const LIMIT_MS = 300_000
