# 我的待办 · Vue 3 + Supabase 云端版

一个**零构建、单文件**的个人效率应用：待办清单 + 今日记账 + 深/浅主题。
前端只有一个 `index.html`（Vue 3 通过 CDN 引入），后端能力全部由 [Supabase](https://supabase.com)（Auth + PostgreSQL + 行级安全）提供，数据按用户隔离、云端同步。

---

## 目录

1. [整体概览](#1-整体概览)
2. [技术栈](#2-技术栈)
3. [仓库结构](#3-仓库结构)
4. [快速开始](#4-快速开始)
5. [整体架构与数据流](#5-整体架构与数据流)
6. [数据库设计与权限模型（重点）](#6-数据库设计与权限模型重点)
7. [前端代码结构（单文件分区）](#7-前端代码结构单文件分区)
8. [功能模块业务逻辑](#8-功能模块业务逻辑)
9. [状态管理与响应式数据流](#9-状态管理与响应式数据流)
10. [已知问题与改进清单](#10-已知问题与改进清单)
11. [开源发布清单](#11-开源发布清单)
12. [常见问题 FAQ](#12-常见问题-faq)

---

## 1. 整体概览

- **形态**：纯静态单页应用（SPA），无 `npm install`、无打包步骤，浏览器直接运行。
- **两类用户界面**：
  - **未登录**：只显示登录 / 注册卡片，无法接触任何数据。
  - **已登录**：进入主应用（待办、统计、账单、主题、备份、退出）。
- **数据归属**：所有待办、账单都带 `user_id`，由 Supabase 行级安全策略（RLS）强制隔离，**每个账号只能读写自己的数据**。
- **本地仅保留**：主题偏好（`localStorage` 键 `vue-todo-theme`）。业务数据不再存浏览器。

---

## 2. 技术栈

| 层 | 技术 | 引入方式 / 位置 |
|---|---|---|
| 视图框架 | Vue 3（Composition API：`ref` / `computed` / `watch` / `onMounted`） | CDN：`unpkg.com/vue@3/dist/vue.global.prod.js` |
| 后端 BaaS | Supabase（Auth、PostgREST、PostgreSQL、RLS） | CDN：`@supabase/supabase-js@2/dist/umd/supabase.js` |
| 样式 | 原生 CSS + CSS 变量（Design Token） | 全部内联在 `index.html` 的 `<style>` |
| 持久化 | Supabase 云端 PostgreSQL；主题用 `localStorage` | — |
| 图标 | Emoji + 内联 SVG（含 favicon data URI） | — |
| 构建 / 包管理 | **无** | 不需要 `package.json` |

> ⚠️ Supabase SDK 必须使用 UMD 产物路径 `…/@supabase/supabase-js@2/dist/umd/supabase.js`。
> 若只写到包名 `@supabase/supabase-js@2`，jsDelivr 可能返回 CommonJS 入口 `dist/index.cjs`，浏览器无法直接使用，会导致 `window.supabase` 为 `undefined`、Vue 挂载失败。

---

## 3. 仓库结构

```
e:\My Project\
├── index.html      # 全部应用：HTML 结构 + CSS 样式 + JS 逻辑（约 1200 行）
├── README.md       # 本文档
└── .gitignore      # 忽略 note.txt、.env、my bills/
```

没有 `src/`、`dist/`、`node_modules/`，也没有独立的后端目录。

---

## 4. 快速开始

### 4.1 本地运行

任选一种静态服务器方式（不要依赖直接双击打开，推荐与 Supabase 回调地址保持一致）：

- VS Code **Live Server**：右键 `index.html` → `Open with Live Server`，默认地址 `http://127.0.0.1:5500/index.html`。
- 或任意静态服务器：`npx serve .`、`python -m http.server` 等。

### 4.2 创建 Supabase 项目并配置凭证

1. 登录 [supabase.com/dashboard](https://supabase.com/dashboard) → **New Project**，选择就近区域并设置数据库密码。
2. **Project Settings → API** 拿到：
   - `Project URL`：形如 `https://xxxxxxxx.supabase.co`（初始化时**不要**带 `/rest/v1/` 后缀）。
   - `anon / publishable key`：形如 `eyJ…` 或新版 `sb_publishable_…`，可用于浏览器端。
3. 填入 `index.html` 顶部脚本中的两个常量：

```js
const SUPABASE_URL = 'https://你的项目ID.supabase.co';
const SUPABASE_ANON_KEY = '你的 anon/publishable key';
```

### 4.3 初始化数据库（全新项目，一次执行）

进入 **SQL Editor → New query**，执行下面的完整脚本。它会建表、开启 RLS、授权、设置 `user_id` 默认值并创建隔离策略。

> 📄 同样的脚本也保存在仓库根目录的 [supabase-setup.sql](./supabase-setup.sql)，文件头部附带分步使用说明，可直接复制执行；下方为完整内容：

```sql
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
```

> **如果你的表是用早期脚本建的（缺少 GRANT 或默认值）**，只需补执行上面脚本中「角色授权」「兜底默认值」「行级策略」三段即可，全部为幂等语句，可重复执行。

### 4.4 配置邮箱验证（二选一）

- **个人自用 / 最省事**：Supabase → **Authentication → Sign In/Providers → Email**，关闭 **Confirm email**。注册后立即拿到会话并进入应用。
- **保留邮箱验证**：到 **Authentication → URL Configuration**，把 `Site URL` 改为你的实际地址（如 `http://127.0.0.1:5500/index.html`），并在 **Redirect URLs** 中加入同一地址，否则确认邮件里的链接会跳到默认的 `http://localhost:3000` 而无法访问。

---

## 5. 整体架构与数据流

```
┌──────────────────────────────┐
│        浏览器 index.html      │
│  Vue 3 视图 + 响应式状态       │
└──────────────┬───────────────┘
              │  supabase-js（HTTPS，自动携带登录 JWT）
              ▼
┌──────────────────────────────────────────────┐
│                 Supabase 云端                 │
│  Auth（邮箱/密码，签发 JWT）                   │
│  PostgREST（/rest/v1/todos、/bills）          │
│  PostgreSQL：todos / bills / auth.users       │
│  RLS 策略 + GRANT + auth.uid() 数据隔离        │
└──────────────────────────────────────────────┘
```

**启动与会话恢复时序：**

1. Vue 挂载，执行 `setup()`：创建 Supabase 客户端、注册 `onAuthStateChange` 监听。
2. `onMounted`：应用本地主题；调用 `sb.auth.getSession()` 尝试恢复刷新前的登录会话。
3. `onAuthStateChange` 同时会在 `INITIAL_SESSION` / `SIGNED_IN` / `TOKEN_REFRESHED` / `SIGNED_OUT` 时触发，统一维护 `user`。
4. 一旦存在 `session.user`：调用 `loadCloudData()`，依次拉取当前用户的 `todos`（按 `created_at` 倒序）和 `bills`（按 `ts` 倒序）。
5. 之后所有增删改都通过 `sb.from(...)` 走云端；成功后再更新本地 `ref`，失败用 `alert` 提示。

---

## 6. 数据库设计与权限模型（重点）

### 6.1 表结构

**`todos` 待办**

| 字段 | 类型 | 说明 |
|---|---|---|
| `id` | uuid PK | 主键，默认 `gen_random_uuid()` |
| `user_id` | uuid NOT NULL FK→`auth.users.id` | 所属用户；`on delete cascade`，删号即清数据；默认 `auth.uid()` |
| `text` | text NOT NULL | 待办内容 |
| `done` | boolean | 是否完成，默认 `false` |
| `created_at` | timestamptz | 创建时间，默认 `now()` |

**`bills` 账单**

| 字段 | 类型 | 说明 |
|---|---|---|
| `id` | uuid PK | 主键 |
| `user_id` | uuid NOT NULL FK | 同上 |
| `cat` | text | 类别 key：`food` / `clothes` / `daily` |
| `amount` | numeric | 金额（元） |
| `hour` | int | 消费时段 `0–23`，每小时一个时段 |
| `ts` | bigint | 点击「记一笔」时的毫秒时间戳 `Date.now()` |
| `created_at` | timestamptz | 入库时间 |

### 6.2 「注册后为什么天然有写权限」——三道门

这是本项目最容易被误解的点。**写权限不是在注册的 JS 代码里单独申请的**，而是由数据库侧三层配置共同保证；注册 / 登录成功后，supabase-js 会在之后每个请求自动带上该用户的 JWT，PostgREST 据此把请求识别为 `authenticated` 角色并提供 `auth.uid()`。

一道写请求要连续通过三道门：

1. **表级 GRANT（PostgreSQL 权限）**
   `grant select/insert/update/delete on ... to authenticated`。
   缺失时报：`permission denied for table todos/bills`。

2. **行级安全 RLS（决定能操作哪些行）**
   每张表启用 RLS，并为增删改查分别建立 `auth.uid() = user_id` 策略。
   缺失或不匹配时报：`new row violates row-level security policy` 或查询结果为空。

3. **`user_id` 赋值（让新行属于当前用户）**
   前端插入时只提交业务字段（`text/done` 或 `cat/amount/hour/ts`），因此列默认值 `default auth.uid()` 必不可少；否则新行 `user_id` 为空，会被 INSERT 的 `WITH CHECK` 拒绝。

> 结论：**不需要为每个新注册用户做任何单独授权动作**。上述 SQL 对所有用户统一生效，新用户注册并登录后即可写入，且只能读到自己的行。

### 6.3 只读自检 SQL（排查权限时使用，不修改数据）

```sql
-- RLS 是否启用
select relname, relrowsecurity from pg_class
where relname in ('todos','bills');

-- 策略是否齐全
select tablename, policyname, cmd, qual, with_check
from pg_policies
where schemaname = 'public' and tablename in ('todos','bills')
order by tablename, cmd;

-- user_id 默认值是否为 auth.uid()
select table_name, column_name, column_default
from information_schema.columns
where table_schema='public' and table_name in ('todos','bills')
  and column_name='user_id';

-- authenticated 是否拥有表权限
select table_name, grantee, privilege_type
from information_schema.role_table_grants
where table_schema='public' and table_name in ('todos','bills')
order by table_name, grantee, privilege_type;
```

---

## 7. 前端代码结构（单文件分区）

`index.html` 自上而下分为四段：

1. **`<head>`（约 1–9 行）**：字符集、视口、标题、内联 favicon、Vue 与 Supabase 两个 CDN。
2. **`<style>`（约 10–700 行）**：
   - 深 / 浅两套 CSS 变量（`[data-theme='dark']` / `[data-theme='light']`）：深色为蓝绿渐变，浅色为 vuejs.org 风格的冷蓝灰白（背景 `#f7f9fb → #eef3f7 → #e2ecf3`，文字 `#2c3e50`）。
   - 双层固定背景 `.bg-dark` / `.bg-light`，用 `opacity` 交叉淡入淡出实现渐变背景的 0.5s 过渡（CSS `transition: background` 对渐变无效，故用两层叠加）。
   - 布局与组件：`.hero`、`.stats`、`.progress-*`、`.input-row`、`.filter-tabs`、`.todo-*`、`.bill-*`、`.login-*`、`.theme-toggle` / `.bill-toggle` / `.logout-btn`（右侧三颗等距悬浮按钮，`top` 分别约为 22 / 80 / 138 px）。
3. **`<body><div id="app">` 模板（约 703–918 行）**：
   - `v-if="!user"`：登录 / 注册卡片 `.login-wrap`。
   - `<template v-else>`：主应用（悬浮按钮、标题、统计卡、进度条、输入、过滤、列表、备份栏、账单浮窗）。
4. **`<script>`（约 920–1234 行）**：Supabase 初始化 + `createApp({ setup() })`，所有状态与方法都在 `setup()` 内定义并在末尾 `return` 给模板。

---

## 8. 功能模块业务逻辑

### 8.1 认证模块（登录 / 注册 / 会话 / 退出）

相关状态：`user`、`isLoginMode`（登录或注册模式）、`authEmail`、`authPassword`、`authError`、`showPassword`。

- **`handleAuth()`**：
  1. 清空旧错误；校验邮箱非空、密码至少 6 位。
  2. 登录模式：`sb.auth.signInWithPassword({ email, password })`，失败把 `error.message` 显示在表单下方。
  3. 注册模式：`sb.auth.signUp({ email, password })`；若开启邮箱验证，需用户去邮箱确认；若关闭确认，Supabase 直接返回会话，`onAuthStateChange` 会自动把 `user` 置上并进入主应用。
- **会话恢复**：`onMounted` 中的 `getSession()` + 全局 `onAuthStateChange` 双保险，刷新页面不掉登录。
- **`logout()`**：`sb.auth.signOut()`，清空 `user/todos/bills`，界面回到登录卡片。
- **密码显隐**：自定义 👁️ / 🙈 按钮切换输入框 `type`，不依赖浏览器原生「显示密码」。

### 8.2 待办模块

- **状态**：`todos`（云端行数组）、`newTodo`（输入）、`filter`（`all/active/done`）。
- **加载**：`loadCloudData()` 中 `select('*').order('created_at', { ascending: false })`。
- **新增 `addTodo()`**：去空格 → 非空校验 → `insert([{ text, done:false }]).select()` → 成功后把返回行 `unshift` 到列表并清空输入框（支持回车或点按钮）。
- **勾选 `toggle(item)`**：本地取反 `done` → `update({ done }).eq('id', item.id)` → 成功后写回 `item.done`；失败弹窗。
- **删除 `remove(item)`**：`delete().eq('id', item.id)` → 成功后从本地数组过滤掉。
- **派生状态**：
  - `doneCount` / `activeCount`：已完成 / 待完成数量。
  - `progress`：完成率百分比（无任务时为 0）。
  - `filteredTodos`：按 `filter` 返回全部 / 进行中 / 已完成。
- **过渡动画**：列表使用 `<transition-group name="list">`。

### 8.3 今日账单模块

- **类别**：`BILL_CATEGORIES` 常量集中维护 `food 餐饮 🍜`、`clothes 服装 👕`、`daily 日用品 🧴`；`catEmoji()` / `catLabel()` 做 key→展示映射。
- **表单状态 `billForm`**：`cat`（默认餐饮）、`amount`、`hour`（打开浮窗时默认当前小时）。
- **时段选择**：24 个按钮的 6×4 网格（`0:00 … 23:00`），点击设置 `billForm.hour`，选中态高亮；替代了早期的下拉框。
- **记账 `addBill()`**：
  1. 校验金额为大于 0 的数字。
  2. 组装 `{ cat, amount:Number, hour:Number, ts:Date.now() }`（**不提交 id / user_id**，由数据库生成 / 默认值填充）。
  3. `insert(...).select()` 成功后把返回行加入 `bills`，清空金额。
- **今日数据**：
  - `isToday(ts)` 用本地年月日判断是否为今天。
  - `todayBills`：过滤今日 → 拷贝 → 按 `ts` 倒序。
  - `billTotal`：今日金额求和并 `toFixed(2)`。
- **展示**：每条显示类别 emoji、`类别 · H:00-H+1:00`、入账时刻 `formatTime(ts)`（`HH:MM`）、金额、删除按钮。
- **删除 `removeBill(item)`**：按 `id` 删除云端行后更新本地数组。
- **浮窗交互**：`billModalOpen` 控制显隐；点遮罩（`@click.self`）或 ✕ 关闭；`openBillModal()` 每次重置小时为当前小时。

### 8.4 主题模块（深 / 浅 + 0.5s 渐变）

- `theme` 取值 `dark | light`，初始读取 `localStorage['vue-todo-theme']`，无缓存时跟随系统 `prefers-color-scheme`。
- `applyTheme(t)` 在 `<html>` 上设置 `data-theme`，触发对应 CSS 变量组。
- `watch(theme)` 同时持久化到 localStorage 并应用属性。
- 背景为两层固定渐变，切换时通过 `opacity` 0.5s 交叉淡入淡出；卡片、输入框、按钮等颜色也带 0.5s 过渡。
- 主题是**设备本地偏好**，不上云（合理设计）。

### 8.5 备份 / 恢复模块

- **导出 `exportData()`**：把当前内存中的 `{ version, exportedAt, todos, bills, theme }` 序列化为 JSON，通过 `Blob` + 临时 `<a download>` 下载 `todo-backup-YYYY-MM-DD.json`。
- **导入 `importData()`**：
  1. 隐藏的 `<input type="file" accept=".json">` 选文件，`FileReader` 读取文本并 `JSON.parse`。
  2. 校验存在 `todos` 与 `bills` 数组。
  3. 去除原 `id`，仅取业务字段，批量 `insert` 到云端（`user_id` 由默认值填充）。
  4. 重新 `loadCloudData()` 刷新，提示成功；文件输入框复位以便重复选择同一文件。
- 注意：当前导入是**追加**而非覆盖，重复导入同一文件会产生重复记录。

---

## 9. 状态管理与响应式数据流

- 未使用 Pinia / Vuex，全部状态集中在 `setup()` 的 `ref` / `computed`。
- **原始状态（ref）**：`user`、`auth*`、`showPassword`、`newTodo`、`filter`、`theme`、`todos`、`bills`、`billModalOpen`、`billForm`、`fileInput`。
- **派生状态（computed）**：`doneCount`、`activeCount`、`progress`、`filteredTodos`、`todayBills`、`billTotal`。
- **副作用**：
  - `watch(theme)` → 写 localStorage + 改 `data-theme`。
  - `onMounted` → 主题初始化 + 会话恢复。
  - `onAuthStateChange` → 登录态与数据加载。
- **云端为唯一事实源**：本地 `todos/bills` 只是云端数据的缓存视图；写操作以云端成功返回为准，避免界面与数据库不一致。

---

## 10. 已知问题与改进清单

> 以下为代码评审结论，**当前版本尚未修改**，按优先级排列。

### P0 — 影响核心可用性

1. **数据库授权 / 默认值 SQL 需确认已执行**
   现象：添加待办或记账弹窗 `permission denied for table ...`，或授权后再报 RLS / `user_id` 错误。
   处理：执行第 4.3 节脚本（或其中 GRANT + DEFAULT + POLICY 三段），并用 6.3 节只读 SQL 自检。

2. **金额 / 时间字段的运行时类型风险（潜在渲染崩溃）**
   PostgREST 对 `numeric`、`bigint` 不保证始终以 JS `number` 返回（可能是字符串）。账单模板中直接调用了 `b.amount.toFixed(2)`（`index.html` 账单列表处），若 `amount` 为字符串会抛 `toFixed is not a function`。
   建议：
   - 模板统一改为 `Number(b.amount).toFixed(2)`；
   - 在 `loadCloudData()` 拉取后做一次归一化：`amount: Number(x.amount)`、`hour: Number(x.hour)`、`ts: Number(x.ts)`、`done: Boolean(x.done)`。

### P1 — 体验 / 数据迁移

3. **邮箱确认链接打不开**：默认 `Site URL` 是 `http://localhost:3000`，与实际 `127.0.0.1:5500` 不符。按 4.4 关闭邮箱验证或修正回调地址。

4. **注册成功后的引导不连贯**：开启邮箱验证时，注册后停留在注册模式、密码未清空，也没有「去登录」的明确引导（当前靠用户手动切回登录）；关闭邮箱验证时，弹窗仍提示去查邮箱，文案有误导。建议根据 `signUp` 返回的 `session` 是否存在给出不同提示，并在需要验证时自动切回登录模式。

5. **页脚文案过时**：主界面底部仍写着「数据保存在本地浏览器中」，迁移 Supabase 后业务数据已在云端，应改为「数据由 Supabase 云端同步，主题保存在本地」之类。

6. **旧版本地数据不会自动上云，且旧备份格式不兼容**：
   - 旧版本待办 / 账单存于 localStorage 键 `vue-todo-list`、`vue-todo-bills`，新版不再读取，升级后界面会是空的（旧数据仍在浏览器中，未删除）。
   - 旧版「导出备份」结构为 `{ data: { 'vue-todo-list': [...], 'vue-todo-bills': [...] } }`，而新版导入要求顶层 `{ todos, bills }`，直接导入旧文件会提示「格式不正确」。
   建议：导入函数兼容两种格式（检测 `parsed.data` 并映射旧键），或提供一次性「迁移本地数据到云端」按钮。

### P2 — 健壮性 / 工程化

7. **SDK 加载失败时容错不完整**：虽然初始化处对 `window.supabase` 做了判空并把客户端命名为 `sb`，但 `setup()` 顶层无条件执行 `sb.auth.onAuthStateChange(...)`，一旦 CDN 失败使 `sb === null`，仍会抛 TypeError 导致整个 Vue 应用挂载失败。建议在 `sb` 为空时提前渲染「网络 / SDK 加载失败」提示并 return。

8. **`loadCloudData()` 可能重复触发**：`onAuthStateChange` 的 `INITIAL_SESSION` 与 `onMounted` 的 `getSession()` 在刷新时各触发一次加载，产生重复请求（结果为全量替换，不会造成重复数据，但有冗余）。可加一个「已加载 / 加载中」标记去重。

9. **导入为追加模式且不去重**：重复导入同一 JSON 会在云端产生重复行；缺少覆盖 / 合并策略与导入前确认。

10. **错误提示未中文化、缺少提交中状态**：当前直接展示 Supabase 英文错误（如 `Invalid login credentials`、`JWT expired`）；登录 / 注册 / 写入按钮也没有 loading 与防重复点击。

11. **开源前的凭证与多租户问题**：`SUPABASE_URL` 与 publishable key 当前硬编码在 `index.html`。publishable/anon key 本身可公开（安全依赖 RLS，**绝不能把 `service_role` key 放进前端或提交到仓库**），但开源后所有使用者会连接**同一个** Supabase 项目、共享同一免费额度。建议改为 `config.js`（提供 `config.example.js`，真实 `config.js` 加入 `.gitignore`）或在文档中明确「使用者需自行创建 Supabase 项目并替换配置」。

---

## 11. 开源发布清单

- [ ] 所有表已启用 RLS，且策略覆盖 SELECT / INSERT / UPDATE / DELETE。
- [ ] 只在前端使用 anon/publishable key；仓库历史中不含 `service_role`、数据库密码、`.env`。
- [ ] 文档说明使用者需自备 Supabase 项目并执行初始化 SQL、替换两个常量（或使用 `config.js`）。
- [ ] 部署到 GitHub Pages / Vercel / Netlify 后，在 Supabase **Authentication → URL Configuration** 更新 `Site URL` 与 `Redirect URLs` 为线上域名。
- [ ] 处理第 10 节 P0 / P1 问题（尤其是金额类型归一化、旧备份兼容、过时文案）。
- [ ] 为项目补充开源 License（如 MIT）。
- [ ] 确认 `.gitignore` 已忽略本地配置与敏感文件（当前含 `.env`、`note.txt`、`my bills/`）。

---

## 12. 常见问题 FAQ

**Q：添加 / 记账弹窗 `permission denied for table todos/bills`？**
A：当前登录角色缺少表级 GRANT。执行第 4.3 节「角色授权」段。

**Q：授权后变成 `violates row-level security policy`？**
A：RLS 策略缺失，或插入时 `user_id` 为空。执行「行级策略」与「`user_id` 默认 `auth.uid()`」两段。

**Q：注册后收不到 / 点不开确认邮件？**
A：个人使用直接关闭 Confirm email（见 4.4）；需要邮件验证则修正 Site URL / Redirect URLs。

**Q：刷新后登录态丢失？**
A：检查是否用了隐私模式、是否清除了站点数据；supabase-js 默认把会话保存在 localStorage。确认页面域名 / 端口与 Supabase 配置一致。

**Q：页面出现 `{{ ... }}` 原文、整体像「错乱」？**
A：说明 Vue 未挂载，通常是 `<script>` 中存在语法错误或 Supabase SDK 未加载（例如变量名与 UMD 全局 `supabase` 冲突、CDN 返回 CommonJS）。查看 F12 Console 第一条红色错误；本项目已通过使用 UMD 路径并将客户端变量命名为 `sb` 解决命名冲突。

**Q：主题切换的渐变为什么是两层背景？**
A：CSS 无法对 `linear-gradient` 做 `transition`。用深、浅两个固定渐变层叠放，切换时对其中一层做 `opacity` 过渡，即可得到平滑交叉淡入效果。
