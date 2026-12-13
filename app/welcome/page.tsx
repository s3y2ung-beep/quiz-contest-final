import { redirect } from 'next/navigation'
import { initProfile } from '@/app/actions'
import Flash from '@/components/Flash'
import { getViewer } from '@/lib/viewer'

// 첫 로그인 뒤 역할과 표시 이름을 정하는 화면. 역할은 한 번 정하면 바꿀 수 없음.
export default async function WelcomePage({ searchParams }: { searchParams: Promise<{ r?: string }> }) {
  const { r } = await searchParams
  const { user, profile } = await getViewer()
  if (!user) redirect('/login')
  if (profile) redirect('/')
  const meta = (user.user_metadata ?? {}) as Record<string, unknown>
  const suggested = typeof meta.user_name === 'string' ? meta.user_name : ''
  return (
    <>
      <h1>처음 오셨네요</h1>
      <Flash r={r} />
      <section className="card">
        <p>역할을 고르고 순위표에 보일 이름을 정함. 역할은 한 번 정하면 바꿀 수 없음.</p>
        <form action={initProfile}>
          <fieldset>
            <legend>역할</legend>
            <label className="choice">
              <input type="radio" name="role" value="player" defaultChecked /> 응시자: 대회에 응시함
            </label>
            <label className="choice">
              <input type="radio" name="role" value="setter" /> 출제자: 대회를 개최하고 문항을 등록함
            </label>
          </fieldset>
          <label className="field">
            표시 이름(순위표에 보임, 이메일은 보이지 않음)
            <input type="text" name="display_name" defaultValue={suggested} maxLength={40} required />
          </label>
          <button type="submit">정하기</button>
        </form>
      </section>
    </>
  )
}
