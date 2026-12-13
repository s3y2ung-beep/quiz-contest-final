'use client'

import { createClient } from '@/lib/supabase/client'

// 깃허브 인증 화면으로 이동하고, 인증 뒤 이 앱의 /auth/callback으로 돌아옴.
export default function GithubButton() {
  async function onClick() {
    const supabase = createClient()
    await supabase.auth.signInWithOAuth({
      provider: 'github',
      options: { redirectTo: `${window.location.origin}/auth/callback` },
    })
  }
  return (
    <button type="button" data-testid="login-github" className="secondary" onClick={onClick}>
      깃허브로 로그인
    </button>
  )
}
