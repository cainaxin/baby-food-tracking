-- 宝宝日记 · Supabase schema（P2 云同步）
-- 在 Supabase SQL Editor 中执行。当前应用为本地优先，此文件供接入时使用。

create table if not exists family (
  id uuid primary key default gen_random_uuid(),
  name text not null default '我们的家',
  invite_code text unique not null,
  created_at timestamptz not null default now()
);

create table if not exists family_member (
  id uuid primary key default gen_random_uuid(),
  family_id uuid not null references family(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  display_name text not null default '家人',
  role text not null default 'member',
  created_at timestamptz not null default now(),
  unique (family_id, user_id)
);

create table if not exists baby (
  id uuid primary key default gen_random_uuid(),
  family_id uuid not null references family(id) on delete cascade,
  name text not null,
  avatar_color text not null default '#0A84FF',
  avatar_url text,
  birth_date date,
  gender text,
  weight_kg numeric,
  height_cm numeric,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- 宝宝个人信息：给已有库补列
alter table baby add column if not exists gender text;
alter table baby add column if not exists weight_kg numeric;
alter table baby add column if not exists height_cm numeric;

-- 用户头像：全家同步
alter table family_member add column if not exists avatar_url text;

-- 每日小结缓存（全家共享，避免重复生成）
create table if not exists daily_summary (
  id uuid primary key default gen_random_uuid(),
  family_id uuid not null references family(id) on delete cascade,
  baby_id uuid not null references baby(id) on delete cascade,
  day_key text not null,
  text text not null,
  created_by text,
  created_at timestamptz not null default now(),
  unique (baby_id, day_key)
);

alter table daily_summary enable row level security;

create policy daily_summary_select on daily_summary
  for select using (is_family_member(family_id));

create policy daily_summary_write on daily_summary
  for all using (is_family_member(family_id))
  with check (is_family_member(family_id));

create table if not exists event (
  id uuid primary key default gen_random_uuid(),
  family_id uuid not null references family(id) on delete cascade,
  baby_id uuid not null references baby(id) on delete cascade,
  type text not null check (type in ('milk','solid','water','diaper','sleep','wake','outing','bath_swim')),
  start_at timestamptz not null,
  end_at timestamptz,
  amount_ml integer check (amount_ml is null or (amount_ml >= 0 and amount_ml <= 2000)),
  note text,
  photo_url text,
  created_by text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- 辅食拍照：给已有库补列
alter table event add column if not exists photo_url text;

create index if not exists event_baby_start_idx on event (baby_id, start_at desc);
create index if not exists baby_family_idx on baby (family_id);

-- RLS：仅家庭成员可访问
alter table family enable row level security;
alter table family_member enable row level security;
alter table baby enable row level security;
alter table event enable row level security;

create or replace function is_family_member(fid uuid)
returns boolean
language sql
security definer
stable
as $$
  select exists (
    select 1 from family_member
    where family_id = fid and user_id = auth.uid()
  );
$$;

create policy family_select on family
  for select using (is_family_member(id));

create policy family_insert on family
  for insert with check (auth.uid() is not null);

create policy family_update on family
  for update using (is_family_member(id))
  with check (is_family_member(id));

create policy member_select on family_member
  for select using (is_family_member(family_id));

create policy member_insert on family_member
  for insert with check (user_id = auth.uid());

create policy member_update on family_member
  for update using (user_id = auth.uid() or is_family_member(family_id))
  with check (user_id = auth.uid() or is_family_member(family_id));

create policy baby_select on baby
  for select using (is_family_member(family_id));

create policy baby_write on baby
  for all using (is_family_member(family_id))
  with check (is_family_member(family_id));

-- 成长记录：身高体重随时间变化
create table if not exists growth (
  id uuid primary key default gen_random_uuid(),
  family_id uuid not null references family(id) on delete cascade,
  baby_id uuid not null references baby(id) on delete cascade,
  day_key text not null,
  weight_kg numeric,
  height_cm numeric,
  note text,
  created_by text,
  created_at timestamptz not null default now(),
  unique (baby_id, day_key)
);

alter table growth enable row level security;

create policy growth_select on growth
  for select using (is_family_member(family_id));

create policy growth_write on growth
  for all using (is_family_member(family_id))
  with check (is_family_member(family_id));

create policy event_select on event
  for select using (is_family_member(family_id));

create policy event_write on event
  for all using (is_family_member(family_id))
  with check (is_family_member(family_id));

-- Realtime（Supabase Dashboard → Database → Replication 中开启 event / baby）
-- create publication supabase_realtime for table event, baby;

-- Storage：头像桶（Dashboard → Storage → New bucket）
--   name: avatars  Public: ON（或关闭公开并用 signed URL）
insert into storage.buckets (id, name, public)
values ('avatars', 'avatars', true)
on conflict (id) do nothing;

create policy avatar_read on storage.objects
  for select using (bucket_id = 'avatars');

create policy avatar_insert on storage.objects
  for insert with check (bucket_id = 'avatars');

create policy avatar_update on storage.objects
  for update using (bucket_id = 'avatars');

-- 反馈与建议（家人提交，主账号在 App 内查看）
create table if not exists feedback (
  id uuid primary key default gen_random_uuid(),
  family_id uuid not null references family(id) on delete cascade,
  content text not null,
  contact text,
  created_by text,
  status text not null default 'pending' check (status in ('pending','done')),
  created_at timestamptz not null default now()
);

alter table feedback enable row level security;

-- 开发者判定：按主账号邮箱识别（先建函数，策略才可用）
create or replace function is_developer()
returns boolean
language sql
security definer
stable
as $$
  select lower(coalesce(
    (select email from auth.users where id = auth.uid()),
    ''
  )) = '1252568105@qq.com';
$$;

grant execute on function is_developer() to authenticated;

create policy feedback_insert on feedback
  for insert with check (is_family_member(family_id));

create policy feedback_select on feedback
  for select using (is_developer());

create policy feedback_update on feedback
  for update using (is_developer())
  with check (is_developer());

-- Storage：辅食照片桶（Dashboard → Storage → New bucket）
--   name: event-photos  Public: ON
insert into storage.buckets (id, name, public)
values ('event-photos', 'event-photos', true)
on conflict (id) do nothing;

create policy event_photo_read on storage.objects
  for select using (bucket_id = 'event-photos');

create policy event_photo_insert on storage.objects
  for insert with check (bucket_id = 'event-photos');
