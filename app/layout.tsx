import type { Metadata } from 'next'
import Link from 'next/link'
import './globals.css'
import { getViewer } from '@/lib/viewer'
import { signOutAction } from '@/app/actions'
import { BUILD_SHA, SUBMITTER } from '@/lib/config'

export const metadata: Metadata = {
  title: '공정한 온라인 퀴즈 대회',
  description: '출제자가 대회를 열고 응시자가 제한 시간 안에 푸는 퀴즈 대회 웹 앱',
}

export default async function RootLayout({ children }: { children: React.ReactNode }) {
  const { user, profile } = await getViewer()
  return (
    <html lang="ko">
      <body>
        <header className="top">
          <Link href="/" className="brand">
            퀴즈 대회
          </Link>
          <nav>
            {user ? (
              <>
                <span className="who">
                  {profile ? `${profile.display_name} (${profile.role === 'setter' ? '출제자' : '응시자'})` : '역할 미선택'}
                </span>
                <form action={signOutAction} className="inline">
                  <button type="submit" data-testid="logout">
                    로그아웃
                  </button>
                </form>
              </>
            ) : (
              <Link href="/login">로그인</Link>
            )}
          </nav>
        </header>
        <main>{children}</main>
        <footer className="foot">
          <span>
            빌드 <code data-testid="build-sha">{BUILD_SHA}</code>
          </span>
          <span data-testid="submitter">{SUBMITTER}</span>
        </footer>
      </body>
    </html>
  )
}
