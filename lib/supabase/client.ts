import { createBrowserClient } from '@supabase/ssr'

// 브라우저용. 주소와 publishable 키만 씀(공개되어도 되는 값).
export function createClient() {
  return createBrowserClient(
    process.env.NEXT_PUBLIC_SUPABASE_URL!,
    process.env.NEXT_PUBLIC_SUPABASE_PUBLISHABLE_KEY!,
  )
}
