// 결과 안내(공고 2.6.6항 result). 첫 낱말은 「제출」, 「지각」, 「막힘」, 「실패」 가운데 하나.
export default function Flash({ r }: { r?: string }) {
  if (!r) return null
  return (
    <p data-testid="result" className="flash" role="status">
      {r}
    </p>
  )
}
