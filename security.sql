-- ============================================
-- 龙虎榜安全加固 SQL
-- 请在 Supabase SQL Editor 中执行
-- ============================================

-- 1. 启用 pgcrypto 扩展（用于密码哈希）
CREATE EXTENSION IF NOT EXISTS pgcrypto;

-- 2. 新建 config 表存储管理员密码哈希
CREATE TABLE IF NOT EXISTS config (
  key text PRIMARY KEY,
  value text NOT NULL
);

-- 插入管理员密码（admin123 的哈希）
INSERT INTO config (key, value)
VALUES ('admin_password', crypt('admin123', gen_salt('bf')))
ON CONFLICT (key) DO UPDATE SET value = EXCLUDED.value;

-- 3. 将 groups 表已有明文密码转为哈希
UPDATE groups SET password = crypt(password, gen_salt('bf'))
WHERE password NOT LIKE '$2%';

-- 4. 创建管理员验证函数
CREATE OR REPLACE FUNCTION verify_admin(pwd text)
RETURNS boolean AS $$
  SELECT EXISTS(SELECT 1 FROM config WHERE key='admin_password' AND value=crypt(pwd, value));
$$ LANGUAGE sql;

-- 5. 创建小组长验证函数
CREATE OR REPLACE FUNCTION verify_leader(gid bigint, pwd text)
RETURNS boolean AS $$
  SELECT EXISTS(SELECT 1 FROM groups WHERE id=gid AND password=crypt(pwd, password));
$$ LANGUAGE sql;

-- 6. 创建小组 CRUD 函数
CREATE OR REPLACE FUNCTION create_group(name text, password text)
RETURNS groups AS $$
  INSERT INTO groups(name, password) VALUES(name, crypt(password, gen_salt('bf'))) RETURNING *;
$$ LANGUAGE sql;

CREATE OR REPLACE FUNCTION update_group_name(gid bigint, name text)
RETURNS groups AS $$
  UPDATE groups SET name=name WHERE id=gid RETURNING *;
$$ LANGUAGE sql;

CREATE OR REPLACE FUNCTION update_group_password(gid bigint, password text)
RETURNS groups AS $$
  UPDATE groups SET password=crypt(password, gen_salt('bf')) WHERE id=gid RETURNING *;
$$ LANGUAGE sql;

CREATE OR REPLACE FUNCTION delete_group(gid bigint)
RETURNS void AS $$
  DELETE FROM groups WHERE id=gid;
$$ LANGUAGE sql;

CREATE OR REPLACE FUNCTION update_group_score(gid bigint, delta int)
RETURNS groups AS $$
  UPDATE groups SET group_score=group_score+delta WHERE id=gid RETURNING *;
$$ LANGUAGE sql;

-- 7. 创建成员 CRUD 函数
CREATE OR REPLACE FUNCTION add_member(gid bigint, mname text, mscore int)
RETURNS members AS $$
  INSERT INTO members(group_id, name, score) VALUES(gid, mname, mscore) RETURNING *;
$$ LANGUAGE sql;

CREATE OR REPLACE FUNCTION update_member(mid bigint, mname text, mscore int)
RETURNS members AS $$
  UPDATE members SET name=mname, score=mscore WHERE id=mid RETURNING *;
$$ LANGUAGE sql;

CREATE OR REPLACE FUNCTION delete_member(mid bigint)
RETURNS void AS $$
  DELETE FROM members WHERE id=mid;
$$ LANGUAGE sql;

CREATE OR REPLACE FUNCTION update_member_score(mid bigint, delta int)
RETURNS members AS $$
  UPDATE members SET score=score+delta WHERE id=mid RETURNING *;
$$ LANGUAGE sql;

-- 8. 收紧 RLS 策略：只允许读取，写操作走 RPC
DROP POLICY IF EXISTS allow_all_groups ON groups;
DROP POLICY IF EXISTS allow_all_members ON members;

-- 确保 RLS 开启
ALTER TABLE groups ENABLE ROW LEVEL SECURITY;
ALTER TABLE members ENABLE ROW LEVEL SECURITY;

-- 只允许 SELECT
CREATE POLICY "read_groups" ON groups FOR SELECT USING (true);
CREATE POLICY "read_members" ON members FOR SELECT USING (true);
