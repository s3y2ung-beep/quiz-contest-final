import Link from 'next/link'
import { redirect } from 'next/navigation'
import { createContest } from '@/app/actions'
import Flash from '@/components/Flash'
import { fmtKst } from '@/lib/time'
import { getViewer } from '@/lib/viewer'
import type { Contest } from '@/lib/types'

function stateOf(c: Contest, now: number): string {
  if (now < Date.parse(c.starts_at)) return '시작 전'
  if (now <= Date.parse(c.ends_at)) return '진행 중'
  return '끝남'
}

export default async function Home({ searchParams }: { searchParams: Promise<{ r?: string }> }) {
  const { r } = await searchParams
  const { supabase, user, profile } = await getViewer()
  if (user && !profile) redirect('/welcome')

  // 시작 전, 진행 중, 끝난 대회를 모두 한 화면에 보임(쪽 나누기 없음)
  const { data } = await supabase
    .from('qz_contests')
    .select('id, setter_id, title, starts_at, ends_at')
    .order('starts_at', { ascending: false })
    .limit(1000)
  const contests = (data ?? []) as Contest[]
  // eslint-disable-next-line react-hooks/purity -- 상태 표시용. 규칙 판정은 DB가 함
  const now = Date.now()

  return (
    <>
      <h1>퀴즈 대회</h1>
      <Flash r={r} />

      {profile?.role === 'setter' && (
        <section className="card">
          <h2 style={{ marginTop: 0 }}>대회 개최</h2>
          <form action={createContest}>
            <label className="field">
              대회 이름
              <input type="text" name="title" data-testid="contest-title" maxLength={100} required />
            </label>
            <div className="grid2">
              <label className="field">
                시작 시각(한국 시각)
                <input type="datetime-local" name="starts_at" data-testid="contest-starts" required />
              </label>
              <label className="field">
                종료 시각(한국 시각)
                <input type="datetime-local" name="ends_at" data-testid="contest-ends" required />
              </label>
            </div>
            <p className="muted">시작 시각은 지금 이후, 대회 길이는 6분 이상 24시간 이하여야 함.</p>
            <button type="submit" data-testid="contest-save">
              대회 개최
            </button>
          </form>
        </section>
      )}

      <h2>대회 목록 ({contests.length}개)</h2>
      {contests.length === 0 ? (
        <p className="muted">아직 대회가 없음.</p>
      ) : (
        <ul className="list">
          {contests.map((c) => (
            <li key={c.id} className="card">
              <Link href={`/contests/${c.id}`} data-testid="contest-link">
                {c.title}
              </Link>
              <span className="badge">{stateOf(c, now)}</span>
              <div className="muted">
                {fmtKst(c.starts_at)} ~ {fmtKst(c.ends_at)}
              </div>
            </li>
          ))}
        </ul>
      )}
      {!user && (
        <p className="muted">
          응시하거나 대회를 열려면 <Link href="/login">로그인</Link>해야 함.
        </p>
      )}
    </>
  )
}
