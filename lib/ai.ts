// AI 문항 초안(공고 2.5절). OpenRouter를 서버에서만 호출함. 키는 서버 환경 변수에만 있음.
// 1차 모델이 응답하지 않거나 오류이면 2차 모델로 넘어감(강의 7장 방식).

const PRIMARY = process.env.AI_MODEL_PRIMARY || 'nvidia/nemotron-3-ultra-550b-a55b:free'
const FALLBACK = process.env.AI_MODEL_FALLBACK || 'nvidia/nemotron-3.5-super-vl:free'
const TIMEOUT_MS = 25_000

export type Draft = {
  body: string
  choices: string[]
  correct_choice: number
  criterion: string
  evidence: string
  evidence_source: string
}

export type DraftResult =
  | { ok: true; drafts: Draft[]; model: string }
  | { ok: false; reason: string }

const SYSTEM = `너는 퀴즈 출제 도우미다. 사용자가 준 자료만 근거로 4지선다 문항 초안 3개를 만든다.
반드시 아래 JSON 형식만 출력한다(설명, 마크다운 금지).
{"questions":[{"body":"문항 본문","choices":["선택지1","선택지2","선택지3","선택지4"],"correct_choice":1,"criterion":"","evidence":"자료에서 그대로 복사한 문장","evidence_source":"자료의 어느 부분인지"}]}
규칙:
- evidence는 자료에 있는 문장을 한 글자도 바꾸지 말고 그대로 복사한다.
- evidence_source에는 근거를 자료의 어디서 가져왔는지(예: 첫 문단) 적는다.
- 선택지 4개는 서로 달라야 한다. correct_choice는 정답 선택지의 번호(1~4)다.
- 본문이나 선택지에 최상급 표현(가장, 최초, 최고, 제일, 최대, 최소)을 쓰면 criterion에 판단 기준(무엇으로 잰 것인지, 언제 기준인지)을 적는다. 쓰지 않으면 criterion은 빈 문자열이다.
- 숫자(수치, 순위, 연도)는 자료에 있는 그대로 쓴다.`

function cut(v: unknown, max: number): string | null {
  if (typeof v !== 'string') return null
  const t = v.trim()
  return t.length > max ? null : t
}

export function parseDrafts(text: string): Draft[] {
  const a = text.indexOf('{')
  const b = text.lastIndexOf('}')
  if (a < 0 || b <= a) return []
  let json: unknown
  try {
    json = JSON.parse(text.slice(a, b + 1))
  } catch {
    return []
  }
  const list = (json as { questions?: unknown }).questions
  if (!Array.isArray(list)) return []
  const out: Draft[] = []
  for (const q of list.slice(0, 5)) {
    if (typeof q !== 'object' || q === null) continue
    const o = q as Record<string, unknown>
    const body = cut(o.body, 500)
    const choices = Array.isArray(o.choices) ? o.choices.map((c) => cut(c, 200)) : []
    const correct = Number(o.correct_choice)
    if (!body || choices.length !== 4 || choices.some((c) => c === null)) continue
    if (!Number.isInteger(correct) || correct < 1 || correct > 4) continue
    out.push({
      body,
      choices: choices as string[],
      correct_choice: correct,
      criterion: cut(o.criterion, 500) ?? '',
      evidence: cut(o.evidence, 1000) ?? '',
      evidence_source: cut(o.evidence_source, 500) ?? '',
    })
  }
  return out
}

export async function generateDrafts(source: string): Promise<DraftResult> {
  const key = process.env.OPENROUTER_API_KEY
  if (!key) return { ok: false, reason: 'AI 설정이 없음' }
  for (const model of [PRIMARY, FALLBACK]) {
    try {
      const res = await fetch('https://openrouter.ai/api/v1/chat/completions', {
        method: 'POST',
        headers: { Authorization: `Bearer ${key}`, 'Content-Type': 'application/json' },
        body: JSON.stringify({
          model,
          temperature: 0.3,
          messages: [
            { role: 'system', content: SYSTEM },
            { role: 'user', content: `자료:\n"""\n${source}\n"""` },
          ],
        }),
        signal: AbortSignal.timeout(TIMEOUT_MS),
      })
      if (!res.ok) continue
      const j = (await res.json()) as { choices?: { message?: { content?: string } }[] }
      const content = j.choices?.[0]?.message?.content
      if (typeof content !== 'string') continue
      const drafts = parseDrafts(content)
      if (drafts.length > 0) return { ok: true, drafts, model }
    } catch {
      // 시간 초과나 네트워크 오류: 다음 모델로 넘어감
    }
  }
  return { ok: false, reason: 'AI 모델이 응답하지 않거나 오류가 났음' }
}
