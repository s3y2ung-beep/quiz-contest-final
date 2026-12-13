import { redirect } from 'next/navigation'
import { loginAction } from '@/app/actions'
import Flash from '@/components/Flash'
import GithubButton from '@/components/GithubButton'
import { getViewer } from '@/lib/viewer'

export default async function LoginPage({ searchParams }: { searchParams: Promise<{ r?: string }> }) {
  const { r } = await searchParams
  const { user } = await getViewer()
  if (user) redirect('/')
  return (
    <>
      <h1>로그인</h1>
      <Flash r={r} />
      <section className="card">
        <h2>깃허브 계정으로 로그인</h2>
        <GithubButton />
      </section>
      <section className="card">
        <h2>이메일과 비밀번호로 로그인</h2>
        <form action={loginAction}>
          <label className="field">
            이메일
            <input type="email" name="email" data-testid="login-email" autoComplete="username" required />
          </label>
          <label className="field">
            비밀번호
            <input
              type="password"
              name="password"
              data-testid="login-password"
              autoComplete="current-password"
              required
            />
          </label>
          <button type="submit" data-testid="login-submit">
            로그인
          </button>
        </form>
      </section>
      <p className="muted">로그인하지 않아도 대회 목록과 순위표는 볼 수 있음.</p>
    </>
  )
}
