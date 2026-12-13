import Link from 'next/link'
import { notFound, redirect } from 'next/navigation'
import {
  aiDraft,
  approveQuestion,
  deleteQuestion,
  saveQuestion,
  saveSource,
  startAttempt,
  unapproveQuestion,
} from '@/app/actions'
import Flash from '@/components/Flash'
import { isUuid } from '@/lib/flash'
import { fmtKst, LIMIT_MS } from '@/lib/time'
import { getViewer } from '@/lib/viewer'
import type { Contest, Question } from '@/lib/types'

// AI 초안은 모델마다 최대 25초씩 기다림
export const maxDuration = 60

type Status = { now: string; approved_count: number; has_attempt: boolean; submitted: boolean }
type Row = { rank: number; name: string; score: number; elapsed: number }
type AttemptRow = {
  attempt_id: string
  name: string
  started_at: string
  submitted_at: string | null
  late: boolean
  score: number | null
  leave_count: number
}
type MyRow = {
  question_id: string
  body: string
  my_choice?: { no: number; text: string }
  correct_choice?: { no: number; text: string }
}
type My = {
  attempt: boolean
  submitted?: boolean
  late?: boolean
  score?: number
  revealed?: boolean
  rows?: MyRow[]
}

export default async function ContestPage({
  params,
  searchParams,
}: {
  params: Promise<{ id: string }>
  searchParams: Promise<{ r?: string }>
}) {
  const { id } = await params
  const { r } = await searchParams
  if (!isUuid(id)) notFound()
  const { supabase, user, profile } = await getViewer()
  if (user && !profile) redirect('/welcome')

  const { data: c } = await supabase
    .from('qz_contests')
    .select('id, setter_id, title, starts_at, ends_at')
    .eq('id', id)
    .maybeSingle()
  if (!c) notFound()
  const contest = c as Contest

  const isOwner = !!user && contest.setter_id === user.id
  const isPlayer = profile?.role === 'player' && !isOwner

  const [statusRes, boardRes] = await Promise.all([
    supabase.rpc('qz_contest_status', { p_contest: id }),
    supabase.rpc('qz_leaderboard', { p_contest: id }),
  ])
  const status = (statusRes.data ?? null) as Status | null
  const board = (boardRes.data ?? []) as Row[]
  // 시각 판단은 DB 시각을 기준으로 함(화면 표시용으로만 씀)
  // eslint-disable-next-line react-hooks/purity -- 표시용 대체값. 판정은 DB가 함
  const now = status ? Date.parse(status.now) : Date.now()
  const starts = Date.parse(contest.starts_at)
  const ends = Date.parse(contest.ends_at)
  const started = now >= starts
  const inWindow = now >= starts && now <= ends
  const revealAt = ends + LIMIT_MS
  const phase = !started ? '시작 전' : inWindow ? '진행 중' : '끝남'

  let questions: Question[] = []
  let source = ''
  let attempts: AttemptRow[] = []
  if (isOwner) {
    const [qs, src, at] = await Promise.all([
      supabase.from('qz_questions').select('*').eq('contest_id', id).order('created_at'),
      supabase.from('qz_contest_sources').select('source_text').eq('contest_id', id).maybeSingle(),
      supabase.rpc('qz_list_attempts', { p_contest: id }),
    ])
    questions = (qs.data ?? []) as Question[]
    source = (src.data as { source_text: string } | null)?.source_text ?? ''
    attempts = (at.data ?? []) as AttemptRow[]
  }

  let my: My | null = null
  if (isPlayer && status?.has_attempt && status.submitted) {
    const res = await supabase.rpc('qz_my_answers', { p_contest: id })
    my = (res.data ?? null) as My | null
  }

  const approvedOk = status ? status.approved_count >= 5 && status.approved_count <= 20 : false

  return (
    <>
      <p>
        <Link href="/">← 대회 목록</Link>
      </p>
      <h1>
        {contest.title}
        <span className="badge">{phase}</span>
      </h1>
      <p className="muted">
        시작 {fmtKst(contest.starts_at)} · 종료 {fmtKst(contest.ends_at)}
        <br />
        응시 제한 시간 5분 · 정답 공개 {fmtKst(new Date(revealAt).toISOString())}
      </p>
      <Flash r={r} />

      {/* ───────── 출제자 ───────── */}
      {isOwner && (
        <>
          <h2>문항 관리 (출제자)</h2>
          {started ? (
            <p className="card">대회가 시작되어 자료, 문항, 시각을 바꿀 수 없음.</p>
          ) : (
            <>
              <section className="card">
                <h3>대회 자료</h3>
                <form>
                  <input type="hidden" name="contest_id" value={id} />
                  <label className="field">
                    자료(붙여 넣은 글). 근거 문장은 이 자료에서 그대로 따와야 함
                    <textarea name="source_text" data-testid="source-text" defaultValue={source} maxLength={20000} />
                  </label>
                  <div className="row">
                    <button type="submit" formAction={saveSource} data-testid="source-save" className="secondary">
                      자료 저장
                    </button>
                    <button type="submit" formAction={aiDraft} data-testid="ai-draft">
                      AI로 문항 초안 만들기
                    </button>
                  </div>
                  <p className="muted">AI는 최대 50초쯤 걸릴 수 있음. 실패하면 아래 입력 칸에 직접 문항을 등록할 수 있음.</p>
                </form>
              </section>

              <section className="card">
                <h3>문항 직접 입력 (저장하면 초안이 됨)</h3>
                <form action={saveQuestion}>
                  <input type="hidden" name="contest_id" value={id} />
                  <label className="field">
                    본문
                    <textarea name="body" data-testid="question-body" maxLength={500} required />
                  </label>
                  <div className="grid2">
                    {[1, 2, 3, 4].map((n) => (
                      <label className="field" key={n}>
                        선택지 {n}
                        <input type="text" name={`choice_${n}`} data-testid={`question-choice-${n}`} maxLength={200} required />
                      </label>
                    ))}
                  </div>
                  <label className="field">
                    정답 번호(1~4)
                    <input
                      type="number"
                      name="correct_choice"
                      data-testid="question-correct"
                      min={1}
                      max={4}
                      required
                    />
                  </label>
                  <label className="field">
                    판단 기준 (가장, 최초, 최고, 제일, 최대, 최소가 있으면 필수: 무엇으로 잰 것인지, 언제 기준인지)
                    <input type="text" name="criterion" data-testid="question-criterion" maxLength={500} />
                  </label>
                  <label className="field">
                    근거 문장 (자료에서 그대로 따옴)
                    <textarea name="evidence" data-testid="question-evidence" maxLength={1000} />
                  </label>
                  <label className="field">
                    근거의 출처 (자료를 어디서 가져왔는지)
                    <input type="text" name="evidence_source" data-testid="question-evidence-source" maxLength={500} />
                  </label>
                  <button type="submit" data-testid="question-save">
                    초안으로 저장
                  </button>
                </form>
              </section>
            </>
          )}

          <h3>
            문항 목록 (승인 {questions.filter((q) => q.approved).length}개 / 전체 {questions.length}개)
          </h3>
          {questions.length === 0 && <p className="muted">아직 문항이 없음.</p>}
          <ul className="list">
            {questions.map((q) => (
              <li key={q.id} className="card">
                <p>
                  <strong>{q.body}</strong>
                  <span className="badge">{q.approved ? '승인함' : '초안'}</span>
                  <span className="badge">{q.source_kind === 'ai' ? 'AI' : '직접'}</span>
                </p>
                <ol>
                  {q.choices.map((ch, i) => (
                    <li key={i}>
                      {ch}
                      {q.correct_choice === i + 1 ? ' ← 지정한 답' : ''}
                    </li>
                  ))}
                </ol>
                <p className="muted">
                  판단 기준: {q.criterion || '(없음)'}
                  <br />
                  근거 문장: {q.evidence || '(없음)'}
                  <br />
                  근거의 출처: {q.evidence_source || '(없음)'}
                </p>
                {!started && (
                  <div className="row">
                    <form action={q.approved ? unapproveQuestion : approveQuestion} className="inline">
                      <input type="hidden" name="contest_id" value={id} />
                      <input type="hidden" name="question_id" value={q.id} />
                      {q.approved ? (
                        <button type="submit" data-testid="question-unapprove" className="secondary">
                          승인 취소
                        </button>
                      ) : (
                        <button type="submit" data-testid="question-approve">
                          승인
                        </button>
                      )}
                    </form>
                    <form action={deleteQuestion} className="inline">
                      <input type="hidden" name="contest_id" value={id} />
                      <input type="hidden" name="question_id" value={q.id} />
                      <button type="submit" className="danger">
                        삭제
                      </button>
                    </form>
                  </div>
                )}
              </li>
            ))}
          </ul>

          <h2>응시 목록</h2>
          {attempts.length === 0 ? (
            <p className="muted">아직 응시한 사람이 없음.</p>
          ) : (
            <table>
              <thead>
                <tr>
                  <th>이름</th>
                  <th>시작</th>
                  <th>상태</th>
                  <th>점수</th>
                  <th>화면을 벗어난 횟수</th>
                </tr>
              </thead>
              <tbody>
                {attempts.map((a) => (
                  <tr key={a.attempt_id}>
                    <td>{a.name}</td>
                    <td>{fmtKst(a.started_at)}</td>
                    <td>{a.submitted_at ? (a.late ? '지각 제출' : '제출') : '푸는 중'}</td>
                    <td>{a.score ?? '-'}</td>
                    <td data-testid="leave-count">{a.leave_count}</td>
                  </tr>
                ))}
              </tbody>
            </table>
          )}
        </>
      )}

      {/* ───────── 응시자 ───────── */}
      {!user && (
        <p className="card">
          응시하려면 <Link href="/login">로그인</Link>해야 함. 순위표는 로그인하지 않아도 볼 수 있음.
        </p>
      )}
      {isPlayer && status && (
        <section>
          <h2>응시</h2>
          {!status.has_attempt &&
            (inWindow && approvedOk ? (
              <form action={startAttempt}>
                <input type="hidden" name="contest_id" value={id} />
                <p className="muted">응시를 시작하면 5분 안에 제출해야 함. 한 대회에 한 번만 응시할 수 있음.</p>
                <button type="submit" data-testid="start-attempt">
                  응시 시작
                </button>
              </form>
            ) : (
              <p className="card">
                지금은 응시할 수 없음:{' '}
                {!inWindow ? '대회 시간(시작 시각과 종료 시각 사이)이 아님.' : '승인된 문항이 5개 이상 20개 이하가 아님.'}
              </p>
            ))}
          {status.has_attempt && !status.submitted && (
            <p className="card">
              응시 중인 시험이 있음. <Link href={`/contests/${id}/attempt`}>이어서 풀기</Link>
            </p>
          )}
        </section>
      )}
      {my && my.submitted && (
        <section>
          <h2>내 답안</h2>
          <div data-testid="my-answers">
            <p>
              내 점수: <strong data-testid="my-score">{my.score}</strong>
              {my.late ? ' (제한 시간이 지난 뒤 제출해 0점으로 기록됨)' : ''}
            </p>
            <ol className="list">
              {(my.rows ?? []).map((row, i) => (
                <li key={row.question_id} className="card" data-testid="my-answer-row">
                  <p>
                    {i + 1}. {row.body}
                  </p>
                  <p>
                    내가 고른 선택지: <span data-testid="my-choice">{row.my_choice?.text ?? '(고르지 않음)'}</span>
                  </p>
                  {my.revealed && row.correct_choice && (
                    <p>
                      정답 선택지: <span data-testid="correct-choice">{row.correct_choice.text}</span>
                    </p>
                  )}
                </li>
              ))}
            </ol>
          </div>
          {!my.revealed && <p className="muted">문항별 결과는 {fmtKst(new Date(revealAt).toISOString())} 이후에 볼 수 있음.</p>}
        </section>
      )}

      {/* ───────── 순위표(누구나) ───────── */}
      <h2>순위표</h2>
      {board.length === 0 ? (
        <p className="muted">제한 시간 안에 제출한 응시가 아직 없음.</p>
      ) : (
        <table>
          <thead>
            <tr>
              <th>순위</th>
              <th>이름</th>
              <th>점수</th>
              <th>걸린 시간(초)</th>
            </tr>
          </thead>
          <tbody>
            {board.map((row, i) => (
              <tr key={i} data-testid="leaderboard-row">
                <td data-testid="rank">{row.rank}</td>
                <td data-testid="name">{row.name}</td>
                <td data-testid="score">{row.score}</td>
                <td data-testid="elapsed">{row.elapsed}</td>
              </tr>
            ))}
          </tbody>
        </table>
      )}
    </>
  )
}
