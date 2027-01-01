-- =====================================================================
-- 我的待办 · Supabase 数据库初始化脚本（与 README 4.3 节内容一致）
-- ---------------------------------------------------------------------
-- 【这个脚本做什么】
--   1. 创建两张业务表：public.todos（待办）、public.bills（账单）
--   2. 为两张表开启行级安全（RLS）
--   3. 授予 authenticated（已登录用户）角色表级增删改查权限
--   4. 设置 user_id 列默认值为 auth.uid()，插入时自动归属当前用户
--   5. 创建 RLS 策略，保证每个账号只能读写自己的数据
--
-- 【使用步骤】（无需安装 psql / Supabase CLI，在网页后台操作）
--   1. 登录 https://supabase.com/dashboard ，打开你的项目
--   2. 左侧菜单进入 SQL Editor（闪电图标）→ 点 New query
--   3. 用文本编辑器打开本文件，复制全部内容，粘贴到 SQL 编辑区
--   4. 点右下角 Run（或按 Ctrl + Enter）
--   5. 结果区出现 “Success. No rows returned” 即执行成功
--
-- 【可否重复执行】
--   可以。脚本全部为幂等语句：create table if not exists、
--   drop policy if exists + create policy，重复执行不会清空数据，
--   也不会产生重复策略；可用于老项目补齐 GRANT / 默认值 / RLS。
--
-- 【执行后自检】
--   打开应用页面注册/登录，添加一条待办和一笔账单并刷新页面，
--   数据仍在即说明“授权 + user_id 默认值 + RLS”链路全部生效。
--   排查用的只读检查 SQL 见 README 6.3 节。
--
-- 【安全提示】
--   本脚本只包含数据库结构与策略，不含任何密钥。
--   前端 index.html 中使用的是可公开的 anon / publishable key；
--   service_role（secret）密钥严禁写入前端或提交到 Git 仓库。
-- =====================================================================

-- ========== 待办表 ==========
create table if not exists public.todos (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid()
             references auth.users(id) on delete cascade,
  text text not null,
  done boolean not null default false,
  created_at timestamptz not null default now()
);

-- ========== 账单表 ==========
create table if not exists public.bills (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid()
             references auth.users(id) on delete cascade,
  cat text not null,                 -- food | clothes | daily
  amount numeric not null,           -- 金额
  hour int not null,                 -- 消费时段 0-23（每小时一个时段）
  ts bigint not null,                -- 记账时刻的毫秒时间戳
  created_at timestamptz not null default now()
);

-- ========== 开启行级安全 ==========
alter table public.todos  enable row level security;
alter table public.bills  enable row level security;

-- ========== 角色授权（登录用户可对表做 CRUD；最终仍由 RLS 限定行范围） ==========
grant usage on schema public to authenticated;
grant select, insert, update, delete on public.todos to authenticated;
grant select, insert, update, delete on public.bills to authenticated;

-- ========== 兜底：确保 user_id 插入时自动取当前登录用户 ==========
alter table public.todos alter column user_id set default auth.uid();
alter table public.bills alter column user_id set default auth.uid();

-- ========== todos 行级策略：仅本人 ==========
drop policy if exists "todos_select_own" on public.todos;
drop policy if exists "todos_insert_own" on public.todos;
drop policy if exists "todos_update_own" on public.todos;
drop policy if exists "todos_delete_own" on public.todos;
create policy "todos_select_own" on public.todos for select using (auth.uid() = user_id);
create policy "todos_insert_own" on public.todos for insert with check (auth.uid() = user_id);
create policy "todos_update_own" on public.todos for update using (auth.uid() = user_id);
create policy "todos_delete_own" on public.todos for delete using (auth.uid() = user_id);

-- ========== bills 行级策略：仅本人 ==========
drop policy if exists "bills_select_own" on public.bills;
drop policy if exists "bills_insert_own" on public.bills;
drop policy if exists "bills_update_own" on public.bills;
drop policy if exists "bills_delete_own" on public.bills;
create policy "bills_select_own" on public.bills for select using (auth.uid() = user_id);
create policy "bills_insert_own" on public.bills for insert with check (auth.uid() = user_id);
create policy "bills_update_own" on public.bills for update using (auth.uid() = user_id);
create policy "bills_delete_own" on public.bills for delete using (auth.uid() = user_id);
