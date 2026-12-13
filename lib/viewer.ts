import { cache } from 'react'
import { createClient } from '@/lib/supabase/server'
import type { Profile } from '@/lib/types'

// 한 요청 안에서 한 번만 조회함.
export const getViewer = cache(async () => {
  const supabase = await createClient()
  const {
    data: { user },
  } = await supabase.auth.getUser()
  let profile: Profile | null = null
  if (user) {
    const { data } = await supabase
      .from('qz_profiles')
      .select('user_id, display_name, role')
      .eq('user_id', user.id)
      .maybeSingle()
    profile = (data as Profile | null) ?? null
  }
  return { supabase, user, profile }
})
