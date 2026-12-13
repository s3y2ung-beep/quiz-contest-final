-- 채점용 계정 5개의 프로필(공고 4.2절 1번).
-- 먼저 Supabase 대시보드(Authentication → Users → Add user)에서 아래 이메일로 사용자 5명을 만들고
-- (Auto Confirm User 체크, 비밀번호는 쪽지로 받은 값), 그다음 이 파일을 SQL Editor에서 실행함.
-- 비밀번호는 이 저장소 어디에도 적지 않음.

insert into public.qz_profiles (user_id, display_name, role)
select u.id, v.display_name, v.role
from (values
  ('haewoong150+setter1@gmail.com', '출제자1', 'setter'),
  ('haewoong150+setter2@gmail.com', '출제자2', 'setter'),
  ('haewoong150+player1@gmail.com', '응시자1', 'player'),
  ('haewoong150+player2@gmail.com', '응시자2', 'player'),
  ('haewoong150+player3@gmail.com', '응시자3', 'player')
) as v(email, display_name, role)
join auth.users u on u.email = v.email
on conflict (user_id) do nothing;

-- 확인: 5행이 나와야 함
select p.display_name, p.role, u.email from public.qz_profiles p join auth.users u on u.id = p.user_id
 where u.email like 'haewoong150+%' order by p.display_name;
