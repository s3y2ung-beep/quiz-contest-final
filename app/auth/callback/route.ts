import { NextResponse } from 'next/server'
import { createClient } from '@/lib/supabase/server'

// 깃허브 인증 뒤 돌아오는 곳. 코드를 로그인 세션으로 바꾸고 첫 화면으로 보냄.
export async function GET(request: Request) {
  const url = new URL(request.url)
  const code = url.searchParams.get('code')
  const forwardedHost = request.headers.get('x-forwarded-host')
  const origin =
    process.env.NODE_ENV !== 'development' && forwardedHost ? `https://${forwardedHost}` : url.origin
  if (code) {
    const supabase = await createClient()
    const { error } = await supabase.auth.exchangeCodeForSession(code)
    if (!error) return NextResponse.redirect(`${origin}/`)
  }
  return NextResponse.redirect(`${origin}/login?r=${encodeURIComponent('오류: 깃허브 로그인에 실패했음')}`)
}
