import { NextResponse } from 'next/server'
import { createClient } from '@/lib/supabase/server'
import { friendly, isUuid } from '@/lib/flash'

// 답안 제출. 지각 판정, 채점, 순서 복원은 모두 DB 함수(qz_submit_answers)가 서버 시각으로 함.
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
  const b = body as { contest_id?: unknown; answers?: unknown }
  if (typeof b.contest_id !== 'string' || !isUuid(b.contest_id) || !Array.isArray(b.answers) || b.answers.length > 100) {
    return NextResponse.json({ error: '막힘: 요청 형식이 올바르지 않음' }, { status: 400 })
  }
  const answers = b.answers
    .filter((a): a is { question_id: string; choice: number } => {
      const o = a as { question_id?: unknown; choice?: unknown }
      return typeof o?.question_id === 'string' && isUuid(o.question_id) && Number.isInteger(o.choice)
    })
    .map((a) => ({ question_id: a.question_id, choice: a.choice }))

  const { data, error } = await supabase.rpc('qz_submit_answers', {
    p_contest: b.contest_id,
    p_answers: answers,
  })
  if (error) return NextResponse.json({ error: friendly(error.message) }, { status: 400 })
  return NextResponse.json(data)
}
