export type Profile = { user_id: string; display_name: string; role: 'setter' | 'player' }

export type Contest = {
  id: string
  setter_id: string
  title: string
  starts_at: string
  ends_at: string
}

export type Question = {
  id: string
  contest_id: string
  body: string
  choices: string[]
  correct_choice: number
  approved: boolean
  criterion: string
  evidence: string
  evidence_source: string
  source_kind: string
}

export type AttemptChoice = { no: number; text: string }
export type AttemptQuestion = { id: string; body: string; choices: AttemptChoice[] }
export type AttemptData = {
  submitted: false
  attempt_id: string
  deadline: string
  server_now: string
  expired: boolean
  leave_count: number
  questions: AttemptQuestion[]
}
