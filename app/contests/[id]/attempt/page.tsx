import { notFound, redirect } from 'next/navigation'
import AttemptClient from '@/components/AttemptClient'
import { friendly, go, isUuid } from '@/lib/flash'
import { getViewer } from '@/lib/viewer'
import type { AttemptData } from '@/lib/types'

export default async function AttemptPage({ params }: { params: Promise<{ id: string }> }) {
  const { id } = await params
  if (!isUuid(id)) notFound()
  const { supabase, user } = await getViewer()
  if (!user) redirect('/login')

  // 문항과 섞인 선택지만 받음(정답 없음). 제한 시간이 지나도 제출 전이면 그대로 받음.
  const { data, error } = await supabase.rpc('qz_get_attempt', { p_contest: id })
  if (error) go(`/contests/${id}`, friendly(error.message))
  if (!data || data.submitted) redirect(`/contests/${id}`)
  return <AttemptClient contestId={id} data={data as AttemptData} />
}
