'use server'

import { redirect } from 'next/navigation'
import { createClient } from '@/lib/supabase/server'
import { go, friendly, isUuid } from '@/lib/flash'
import { parseKst } from '@/lib/time'
import { generateDrafts } from '@/lib/ai'

function str(fd: FormData, k: string): string {
  const v = fd.get(k)
  return typeof v === 'string' ? v : ''
}

function cidOf(fd: FormData): string {
  const c = str(fd, 'contest_id')
  if (!isUuid(c)) redirect('/')
  return c
}

async function needUser(back: string) {
  const supabase = await createClient()
  const {
    data: { user },
  } = await supabase.auth.getUser()
  if (!user) go(back, '막힘: 로그인이 필요함')
  return { supabase, user }
}

// ───────── 로그인과 프로필 ─────────
export async function loginAction(fd: FormData) {
  const email = str(fd, 'email').trim()
  const password = str(fd, 'password')
  if (!email || !password) go('/login', '오류: 이메일과 비밀번호를 입력해야 함')
  const supabase = await createClient()
  const { error } = await supabase.auth.signInWithPassword({ email, password })
  if (error) go('/login', '오류: 이메일이나 비밀번호가 맞지 않음')
  redirect('/')
}

export async function signOutAction() {
  const supabase = await createClient()
  await supabase.auth.signOut()
  redirect('/')
}

export async function initProfile(fd: FormData) {
  const { supabase } = await needUser('/login')
  const role = str(fd, 'role')
  const name = str(fd, 'display_name').trim()
  const { error } = await supabase.rpc('qz_init_profile', { p_role: role, p_name: name })
  if (error) go('/welcome', friendly(error.message))
  redirect('/')
}

// ───────── 대회 ─────────
export async function createContest(fd: FormData) {
  const { supabase, user } = await needUser('/login')
  const title = str(fd, 'title').trim()
  const starts = parseKst(str(fd, 'starts_at'))
  const ends = parseKst(str(fd, 'ends_at'))
  if (!title || !starts || !ends) go('/', '막힘: 이름과 시작, 종료 시각을 올바르게 입력해야 함')
  const { data, error } = await supabase
    .from('qz_contests')
    .insert({ setter_id: user.id, title, starts_at: starts, ends_at: ends })
    .select('id')
    .single()
  if (error || !data) go('/', friendly(error?.message))
  redirect(`/contests/${data.id}`)
}

// ───────── 자료와 문항 ─────────
export async function saveSource(fd: FormData) {
  const cid = cidOf(fd)
  const back = `/contests/${cid}`
  const { supabase } = await needUser(back)
  const { error } = await supabase
    .from('qz_contest_sources')
    .upsert({ contest_id: cid, source_text: str(fd, 'source_text') }, { onConflict: 'contest_id' })
  if (error) go(back, friendly(error.message))
  go(back, '저장: 자료를 저장했음')
}

export async function saveQuestion(fd: FormData) {
  const cid = cidOf(fd)
  const back = `/contests/${cid}`
  const { supabase } = await needUser(back)
  const body = str(fd, 'body').trim()
  const choices = [1, 2, 3, 4].map((i) => str(fd, `choice_${i}`).trim())
  const correct = Number(str(fd, 'correct_choice'))
  if (!body || choices.some((c) => !c)) go(back, '막힘: 본문과 선택지 4개를 모두 입력해야 함')
  if (!Number.isInteger(correct) || correct < 1 || correct > 4)
    go(back, '막힘: 정답은 1~4 사이 번호여야 함')
  const { error } = await supabase.from('qz_questions').insert({
    contest_id: cid,
    body,
    choices,
    correct_choice: correct,
    criterion: str(fd, 'criterion').trim(),
    evidence: str(fd, 'evidence').trim(),
    evidence_source: str(fd, 'evidence_source').trim(),
    source_kind: 'manual',
  })
  if (error) go(back, friendly(error.message))
  go(back, '저장: 문항을 초안으로 저장했음')
}

async function setApproved(fd: FormData, approved: boolean) {
  const cid = cidOf(fd)
  const back = `/contests/${cid}`
  const qid = str(fd, 'question_id')
  if (!isUuid(qid)) go(back, '막힘: 문항을 찾을 수 없음')
  const { supabase } = await needUser(back)
  const { data, error } = await supabase
    .from('qz_questions')
    .update({ approved })
    .eq('id', qid)
    .eq('contest_id', cid)
    .select('id')
  if (error) go(back, friendly(error.message))
  if (!data || data.length === 0) go(back, '막힘: 권한이 없거나 문항이 없음')
  go(back, approved ? '저장: 승인했음' : '저장: 승인을 취소했음')
}

export async function approveQuestion(fd: FormData) {
  await setApproved(fd, true)
}

export async function unapproveQuestion(fd: FormData) {
  await setApproved(fd, false)
}

export async function deleteQuestion(fd: FormData) {
  const cid = cidOf(fd)
  const back = `/contests/${cid}`
  const qid = str(fd, 'question_id')
  if (!isUuid(qid)) go(back, '막힘: 문항을 찾을 수 없음')
  const { supabase } = await needUser(back)
  const { data, error } = await supabase
    .from('qz_questions')
    .delete()
    .eq('id', qid)
    .eq('contest_id', cid)
    .select('id')
  if (error) go(back, friendly(error.message))
  if (!data || data.length === 0) go(back, '막힘: 권한이 없거나 문항이 없음')
  go(back, '저장: 문항을 삭제했음')
}

// ───────── AI 문항 초안 ─────────
const AI_SOURCE_MAX = 8000

export async function aiDraft(fd: FormData) {
  const cid = cidOf(fd)
  const back = `/contests/${cid}`
  const { supabase, user } = await needUser(back)
  const source = str(fd, 'source_text')

  const { data: contest } = await supabase
    .from('qz_contests')
    .select('setter_id, starts_at')
    .eq('id', cid)
    .maybeSingle()
  if (!contest || contest.setter_id !== user.id) go(back, '막힘: 이 대회의 출제자만 쓸 수 있음')
  if (Date.now() >= Date.parse(contest.starts_at)) go(back, '막힘: 대회가 시작되어 문항을 만들 수 없음')
  if (!source.trim()) go(back, '실패: 자료를 먼저 붙여 넣어야 함. 아래 입력 칸에서 직접 문항을 등록할 수 있음')
  if (source.length > AI_SOURCE_MAX)
    go(back, `실패: 자료가 너무 길어 AI를 쓸 수 없음(${AI_SOURCE_MAX}자 이하). 아래 입력 칸에서 직접 문항을 등록할 수 있음`)

  // 자료를 먼저 저장함(근거 문장 검사가 이 자료를 기준으로 하기 때문)
  const saved = await supabase
    .from('qz_contest_sources')
    .upsert({ contest_id: cid, source_text: source }, { onConflict: 'contest_id' })
  if (saved.error) go(back, friendly(saved.error.message))

  const result = await generateDrafts(source)
  if (!result.ok)
    go(back, `실패: AI 초안을 만들지 못했음(${result.reason}). 아래 입력 칸에서 직접 문항을 등록할 수 있음`)

  let made = 0
  for (const d of result.drafts) {
    const { error } = await supabase.from('qz_questions').insert({
      contest_id: cid,
      body: d.body,
      choices: d.choices,
      correct_choice: d.correct_choice,
      criterion: d.criterion,
      evidence: d.evidence,
      evidence_source: d.evidence_source,
      source_kind: 'ai',
    })
    if (!error) made += 1
  }
  if (made === 0)
    go(back, '실패: AI가 만든 초안을 저장하지 못했음. 아래 입력 칸에서 직접 문항을 등록할 수 있음')
  go(back, `저장: AI 초안 ${made}개를 만들었음. 승인하기 전에 내용과 근거를 확인할 것`)
}

// ───────── 응시 ─────────
export async function startAttempt(fd: FormData) {
  const cid = cidOf(fd)
  const back = `/contests/${cid}`
  const { supabase } = await needUser(back)
  const { error } = await supabase.rpc('qz_start_attempt', { p_contest: cid })
  if (error) go(back, friendly(error.message))
  redirect(`/contests/${cid}/attempt`)
}
