import { NextResponse } from 'next/server'
import { createClient } from '@/lib/supabase/server'
import { friendly, isUuid } from '@/lib/flash'

// 화면 이탈 기록. 본인의 제출 전 응시에만 횟수를 1 늘림(DB 함수가 검사함).
export async function POST(request: Request) {
  const supabase = await createClient()
  const {
    data: { user },
  } = await supabase.auth.getUser()
  if (!user) return NextResponse.json({ error: '막힘: 로그인이 필요함' }, { status: 401 })

  let body: unknown
  try {
    body = await request.json()
  } catch {
    return NextResponse.json({ error: '막힘: 요청 형식이 올바르지 않음' }, { status: 400 })
  }
  const id = (body as { attempt_id?: unknown }).attempt_id
  if (typeof id !== 'string' || !isUuid(id)) {
    return NextResponse.json({ error: '막힘: 요청 형식이 올바르지 않음' }, { status: 400 })
  }
  const { data, error } = await supabase.rpc('qz_record_leave', { p_attempt: id })
  if (error) return NextResponse.json({ error: friendly(error.message) }, { status: 400 })
  return NextResponse.json({ count: data })
}
