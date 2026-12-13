// 제출자 표시(공고 2.6.9항): 학번 끝 4자리와 이름
export const SUBMITTER = '1938 박소영'

export const BUILD_SHA = (process.env.NEXT_PUBLIC_VERCEL_GIT_COMMIT_SHA ?? 'local').slice(0, 7)
