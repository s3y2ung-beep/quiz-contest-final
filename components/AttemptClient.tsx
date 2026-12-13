'use client'

import Link from 'next/link'
import { useEffect, useMemo, useRef, useState } from 'react'
import type { AttemptData } from '@/lib/types'

function mmss(ms: number) {
  const s = Math.max(0, Math.ceil(ms / 1000))
  return `${Math.floor(s / 60)}:${String(s % 60).padStart(2, '0')}`
}

export default function AttemptClient({ contestId, data }: { contestId: string; data: AttemptData }) {
  const [answers, setAnswers] = useState<Record<string, number>>({})
  const [result, setResult] = useState<string | null>(null)
  const [done, setDone] = useState(false)
  const [busy, setBusy] = useState(false)
  const [leaves, setLeaves] = useState(data.leave_count)
  // 서버 시각과 브라우저 시계의 차이(표시용). 지각 판정은 서버가 함.
  // eslint-disable-next-line react-hooks/purity -- 남은 시간 표시용 시계 차이
  const offset = useMemo(() => Date.parse(data.server_now) - Date.now(), [data.server_now])
  const [left, setLeft] = useState(() => Date.parse(data.deadline) - Date.parse(data.server_now))
  const doneRef = useRef(false)

  useEffect(() => {
    const t = setInterval(() => setLeft(Date.parse(data.deadline) - (Date.now() + offset)), 1000)
    return () => clearInterval(t)
  }, [data.deadline, offset])

  // 화면을 벗어난 횟수를 기록만 함(막지 않음, 점수와 무관)
  useEffect(() => {
    let away = false
    const leave = () => {
      if (away || doneRef.current) return
      away = true
      fetch('/api/attempt/leave', {
        method: 'POST',
        headers: { 'content-type': 'application/json' },
        body: JSON.stringify({ attempt_id: data.attempt_id }),
      })
        .then((r) => r.json())
        .then((j: { count?: number }) => {
          if (typeof j.count === 'number') setLeaves(j.count)
        })
        .catch(() => {})
    }
    const back = () => {
      away = false
    }
    const onVisibility = () => (document.visibilityState === 'hidden' ? leave() : back())
    document.addEventListener('visibilitychange', onVisibility)
    window.addEventListener('blur', leave)
    window.addEventListener('focus', back)
    return () => {
      document.removeEventListener('visibilitychange', onVisibility)
      window.removeEventListener('blur', leave)
      window.removeEventListener('focus', back)
    }
  }, [data.attempt_id])

  async function submit() {
    if (busy || done) return
    setBusy(true)
    try {
      const res = await fetch('/api/attempt/submit', {
        method: 'POST',
        headers: { 'content-type': 'application/json' },
        body: JSON.stringify({
          contest_id: contestId,
          answers: Object.entries(answers).map(([question_id, choice]) => ({ question_id, choice })),
        }),
      })
      const j = (await res.json()) as { kind?: string; score?: number; error?: string }
      if (j.kind === 'submitted') {
        setResult(`제출: 답안을 접수했음. 내 점수는 ${j.score}점임. 대회 화면에서 내 답안을 볼 수 있음`)
        doneRef.current = true
        setDone(true)
      } else if (j.kind === 'late') {
        setResult('지각: 제한 시간이 지난 뒤 제출해 0점으로 기록됨. 순위표에는 들어가지 않음')
        doneRef.current = true
        setDone(true)
      } else {
        setResult(j.error ?? '막힘: 제출하지 못했음')
      }
    } catch {
      setResult('막힘: 제출하지 못했음. 잠시 뒤 다시 시도할 것')
    } finally {
      setBusy(false)
    }
  }

  const expired = left <= 0
  return (
    <>
      <h1>응시 화면</h1>
      <div className="timer">
        {expired ? (
          <strong>제한 시간이 지났음. 지금 제출하면 지각으로 기록되고 0점임.</strong>
        ) : (
          <>
            남은 시간 <strong>{mmss(left)}</strong>
          </>
        )}
        <br />
        <span className="muted">
          응시 화면을 {leaves}번 벗어났습니다. 이 횟수는 출제자에게 보입니다.
        </span>
      </div>

      {data.questions.map((q, i) => (
        <section key={q.id} className="card" data-testid="attempt-question">
          <h3>
            {i + 1}. {q.body}
          </h3>
          {q.choices.map((c) => (
            <label key={c.no} className="choice" data-testid="answer-choice">
              <input
                type="radio"
                name={q.id}
                disabled={done}
                checked={answers[q.id] === c.no}
                onChange={() => setAnswers((a) => ({ ...a, [q.id]: c.no }))}
              />
              <span>{c.text}</span>
            </label>
          ))}
        </section>
      ))}

      <div className="row">
        <button type="button" data-testid="submit-answers" onClick={submit} disabled={busy || done}>
          답안 제출
        </button>
        <Link href={`/contests/${contestId}`}>대회 화면으로 돌아가기</Link>
      </div>
      {result && (
        <p data-testid="result" className="flash" role="status">
          {result}
        </p>
      )}
    </>
  )
}
