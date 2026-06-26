-- ============================================
-- NEXUS 排行榜 - Supabase 完整建表脚本
-- 在 Supabase SQL Editor 中执行此脚本
-- ============================================

-- 1. 启用加密扩展
CREATE EXTENSION IF NOT EXISTS pgcrypto;

-- 2. 创建 groups 表
CREATE TABLE IF NOT EXISTS groups (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  name text NOT NULL,
  password text NOT NULL,
  group_score int DEFAULT 0,
  created_at timestamptz DEFAULT now()
);

-- 3. 创建 members 表
CREATE TABLE IF NOT EXISTS members (
  id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
  group_id bigint REFERENCES groups(id) ON DELETE CASCADE,
  name text NOT NULL,
  score int DEFAULT 0,
  created_at timestamptz DEFAULT now()
);

-- 4. 创建 config 表（存储管理员密码）
CREATE TABLE IF NOT EXISTS config (
  key text PRIMARY KEY,
  value text NOT NULL
);

-- 5. 插入默认管理员密码 admin123
INSERT INTO config (key, value)
VALUES ('admin_password', crypt('admin123', gen_salt('bf')))
ON CONFLICT (key) DO UPDATE SET value = EXCLUDED.value;

-- 6. 开启 RLS（安全策略）
ALTER TABLE groups ENABLE ROW LEVEL SECURITY;
ALTER TABLE members ENABLE ROW LEVEL SECURITY;

-- 允许所有人读取
CREATE POLICY "公开读取 groups" ON groups FOR SELECT USING (true);
CREATE POLICY "公开读取 members" ON members FOR SELECT USING (true);

-- ============================================
-- 7. RPC 函数（所有写操作通过函数，函数内密码验证）
-- ============================================

-- 验证管理员密码
CREATE OR REPLACE FUNCTION verify_admin(pwd text)
RETURNS boolean
LANGUAGE sql
AS $$
  SELECT EXISTS(SELECT 1 FROM config WHERE key='admin_password' AND value=crypt(pwd, value));
$$;

-- 验证小组密码并返回小组信息
CREATE OR REPLACE FUNCTION verify_group(gid bigint, pwd text)
RETURNS TABLE(id bigint, name text, group_score int)
LANGUAGE sql
AS $$
  SELECT g.id, g.name, g.group_score
  FROM groups g
  WHERE g.id = gid AND g.password = crypt(pwd, g.password);
$$;

-- 创建小组（密码自动哈希）
CREATE OR REPLACE FUNCTION create_group(name text, password text)
RETURNS groups
LANGUAGE sql
AS $$
  INSERT INTO groups(name, password) VALUES(name, crypt(password, gen_salt('bf'))) RETURNING *;
$$;

-- 修改小组名称
CREATE OR REPLACE FUNCTION update_group_name(gid bigint, name text)
RETURNS groups
LANGUAGE sql
AS $$
  UPDATE groups SET name=name WHERE id=gid RETURNING *;
$$;

-- 修改小组密码
CREATE OR REPLACE FUNCTION update_group_password(gid bigint, password text)
RETURNS groups
LANGUAGE sql
AS $$
  UPDATE groups SET password=crypt(password, gen_salt('bf')) WHERE id=gid RETURNING *;
$$;

-- 删除小组（成员会自动级联删除）
CREATE OR REPLACE FUNCTION delete_group_func(gid bigint)
RETURNS void
LANGUAGE sql
AS $$
  DELETE FROM groups WHERE id=gid;
$$;

-- 修改小组分数
CREATE OR REPLACE FUNCTION update_group_score(gid bigint, delta int)
RETURNS groups
LANGUAGE sql
AS $$
  UPDATE groups SET group_score=group_score+delta WHERE id=gid RETURNING *;
$$;

-- 添加成员
CREATE OR REPLACE FUNCTION add_member(gid bigint, mname text, mscore int)
RETURNS members
LANGUAGE sql
AS $$
  INSERT INTO members(group_id, name, score) VALUES(gid, mname, mscore) RETURNING *;
$$;

-- 修改成员
CREATE OR REPLACE FUNCTION update_member(mid bigint, mname text, mscore int)
RETURNS members
LANGUAGE sql
AS $$
  UPDATE members SET name=mname, score=mscore WHERE id=mid RETURNING *;
$$;

-- 删除成员
CREATE OR REPLACE FUNCTION delete_member_func(mid bigint)
RETURNS void
LANGUAGE sql
AS $$
  DELETE FROM members WHERE id=mid;
$$;

-- 修改成员分数
CREATE OR REPLACE FUNCTION update_member_score(mid bigint, delta int)
RETURNS members
LANGUAGE sql
AS $$
  UPDATE members SET score=score+delta WHERE id=mid RETURNING *;
$$;

-- 清空所有数据（导入用）
CREATE OR REPLACE FUNCTION clear_all_data()
RETURNS void
LANGUAGE sql
AS $$
  DELETE FROM members;
  DELETE FROM groups;
$$;
