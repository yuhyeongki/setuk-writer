-- Supabase 대시보드 → SQL Editor 에 붙여 넣고 Run 하세요.

-- 1) 사용자별 스타일
create table if not exists public.styles (
  id          uuid primary key default gen_random_uuid(),
  user_id     uuid not null default auth.uid() references auth.users(id) on delete cascade,
  name        text not null,
  guide       text not null,
  examples    jsonb not null default '[]'::jsonb,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  unique (user_id, name)
);

-- 2) 사용자별 설정 (기재 금지어 목록)
create table if not exists public.user_settings (
  user_id     uuid primary key default auth.uid() references auth.users(id) on delete cascade,
  banned      text,
  updated_at  timestamptz not null default now()
);

-- 3) 본인 데이터만 보고 고칠 수 있게 (Row Level Security)
alter table public.styles enable row level security;
alter table public.user_settings enable row level security;

drop policy if exists "own styles" on public.styles;
create policy "own styles" on public.styles
  for all using (auth.uid() = user_id) with check (auth.uid() = user_id);

drop policy if exists "own settings" on public.user_settings;
create policy "own settings" on public.user_settings
  for all using (auth.uid() = user_id) with check (auth.uid() = user_id);

-- =========================================================
-- 4) 가입 승인 기능
-- =========================================================

-- 관리자 목록 (맨 아래에서 선생님 이메일을 넣습니다)
create table if not exists public.admins (
  email text primary key
);
alter table public.admins enable row level security;  -- 정책이 없으므로 앱에서는 읽거나 고칠 수 없음

-- 가입자 승인 상태
create table if not exists public.members (
  user_id     uuid primary key references auth.users(id) on delete cascade,
  email       text,
  name        text,
  status      text not null default 'pending' check (status in ('pending','approved','rejected')),
  created_at  timestamptz not null default now(),
  decided_at  timestamptz
);
alter table public.members enable row level security;

-- 지금 로그인한 사람이 (이메일 인증된) 관리자인지
create or replace function public.is_admin()
returns boolean language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.admins a
    join auth.users u on lower(u.email) = lower(a.email)
    where u.id = auth.uid() and u.email_confirmed_at is not null
  );
$$;

-- 지금 로그인한 사람이 사용 승인됐는지 (관리자는 항상 승인)
create or replace function public.is_approved()
returns boolean language sql stable security definer set search_path = public as $$
  select public.is_admin() or exists (
    select 1 from public.members where user_id = auth.uid() and status = 'approved'
  );
$$;

drop policy if exists "see own or admin" on public.members;
create policy "see own or admin" on public.members
  for select using (user_id = auth.uid() or public.is_admin());

drop policy if exists "admin decides" on public.members;
create policy "admin decides" on public.members
  for update using (public.is_admin()) with check (public.is_admin());

-- 새로 가입하면 자동으로 '승인 대기' 등록
create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  insert into public.members (user_id, email, name)
  values (new.id, new.email,
          coalesce(new.raw_user_meta_data->>'full_name', new.raw_user_meta_data->>'name'))
  on conflict (user_id) do nothing;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- 이미 가입한 사람들도 대기 목록에 넣기
insert into public.members (user_id, email, name)
select id, email, coalesce(raw_user_meta_data->>'full_name', raw_user_meta_data->>'name')
from auth.users
on conflict (user_id) do nothing;

-- 5) 로그인 사용자에게 테이블 사용 권한 (최근 Supabase 프로젝트는 자동으로 주지 않음)
grant usage on schema public to authenticated;
grant select, insert, update, delete on public.styles to authenticated;
grant select, insert, update, delete on public.user_settings to authenticated;
grant select, update on public.members to authenticated;
grant execute on function public.is_admin() to authenticated;
grant execute on function public.is_approved() to authenticated;

-- ★ 관리자 이메일: 아래 주소를 선생님 Google(또는 가입) 이메일로 바꾸고 실행하세요.
insert into public.admins (email) values ('여기에_선생님_이메일@gmail.com')
on conflict do nothing;

-- =========================================================
-- 6) 작성 영역별 스타일 (교과 세특 / 자율 / 동아리 / 진로 / 행동특성)
--    이미 앞부분을 실행했다면 이 부분만 실행해도 됩니다.
-- =========================================================
alter table public.styles add column if not exists category text not null default 'subject';
alter table public.styles drop constraint if exists styles_user_id_name_key;
alter table public.styles drop constraint if exists styles_user_cat_name_key;
alter table public.styles add constraint styles_user_cat_name_key unique (user_id, category, name);
