import { createServerClient } from '@supabase/ssr'
import { cookies } from 'next/headers'

// 서버에서 쓰는 Supabase 클라이언트. 로그인한 사용자의 세션(쿠키)이 실린 publishable 키만 씀.
// secret 키(service_role)는 이 앱 어디에도 쓰지 않음.
export async function createClient() {
  const cookieStore = await cookies()
  return createServerClient(
    process.env.NEXT_PUBLIC_SUPABASE_URL!,
    process.env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY!,
    {
      cookies: {
        getAll() {
          return cookieStore.getAll()
        },
        setAll(list) {
          try {
            list.forEach(({ name, value, options }) => cookieStore.set(name, value, options))
          } catch {
            // 서버 컴포넌트에서는 쿠키를 쓸 수 없음. proxy.ts가 세션을 갱신하므로 무시함.
          }
        },
      },
    },
  )
}
