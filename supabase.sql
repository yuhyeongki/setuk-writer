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
