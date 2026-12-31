-- ============================================================================
-- UTCC Engineering Esports 2026 — Phase 1 Supabase Schema & RLS Policies
-- วิธีใช้: เปิด Supabase Dashboard -> SQL Editor -> New query -> วางทั้งหมดแล้วกด Run
-- ============================================================================

-- 1. ตาราง profiles (เชื่อมกับ auth.users ของ Supabase เพื่อแยกสิทธิ์ student / admin)
CREATE TABLE IF NOT EXISTS public.profiles (
  id           UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  email        TEXT,
  display_name TEXT,
  student_id   VARCHAR(13) UNIQUE,
  role         TEXT NOT NULL DEFAULT 'student' CHECK (role IN ('student', 'admin')),
  created_at   TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- ฟังก์ชันสร้าง profile อัตโนมัติเมื่อมีผู้ใช้สมัครสมาชิกใหม่
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  INSERT INTO public.profiles (id, email, display_name, role)
  VALUES (
    NEW.id,
    NEW.email,
    COALESCE(NEW.raw_user_meta_data->>'display_name', split_part(NEW.email, '@', 1)),
    'student'
  )
  ON CONFLICT (id) DO NOTHING;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
  AFTER INSERT ON auth.users
  FOR EACH ROW EXECUTE FUNCTION public.handle_new_user();

-- Helper function ตรวจสิทธิ์ admin (ใช้ใน RLS)
CREATE OR REPLACE FUNCTION public.is_admin()
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.profiles
    WHERE id = auth.uid() AND role = 'admin'
  );
$$;

-- 2. ตาราง registrations (ข้อมูลลงทะเบียนยืนยันตัวตนนักศึกษาคณะวิศวกรรมศาสตร์)
CREATE TABLE IF NOT EXISTS public.registrations (
  id             UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id        UUID REFERENCES auth.users(id) ON DELETE SET NULL DEFAULT auth.uid(),
  student_id     VARCHAR(13) UNIQUE NOT NULL,
  full_name      VARCHAR(150) NOT NULL,
  nickname       VARCHAR(60) NOT NULL,
  year_level     VARCHAR(20) NOT NULL,           -- 'ปี 1' | 'ปี 2' | 'ปี 3' | 'ปี 4'
  major          VARCHAR(150) NOT NULL,
  contact_type   VARCHAR(20) NOT NULL,           -- 'Discord' | 'Line' | 'IG'
  contact_handle VARCHAR(120) NOT NULL,
  evidence_path  TEXT NOT NULL,                  -- path ไฟล์ใน private bucket 'evidence'
  evidence_name  TEXT,
  status         VARCHAR(20) NOT NULL DEFAULT 'pending'
                 CHECK (status IN ('pending', 'approved', 'rejected')),
  reject_reason  TEXT DEFAULT '',
  reviewed_by    UUID REFERENCES auth.users(id),
  reviewed_at    TIMESTAMPTZ,
  created_at     TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 3. ตาราง games (รายการเกมที่เปิดให้โหวต)
CREATE TABLE IF NOT EXISTS public.games (
  id         VARCHAR(40) PRIMARY KEY,
  name       VARCHAR(100) NOT NULL,
  genre      VARCHAR(80),
  platform   VARCHAR(30),
  sort_order SMALLINT NOT NULL DEFAULT 0,
  is_active  BOOLEAN NOT NULL DEFAULT TRUE
);

INSERT INTO public.games (id, name, genre, platform, sort_order, is_active) VALUES
  ('valorant', 'Valorant',             '5v5 Tactical FPS', 'PC',     1, TRUE),
  ('rov',      'RoV',                  '5v5 MOBA',         'Mobile', 2, TRUE),
  ('apex',     'Apex Legends',         'Battle Royale',    'PC',     3, TRUE),
  ('fconline', 'FC Online',            'Sports / Football','PC',     4, TRUE),
  ('other',    'เสนอเกมอื่นเพิ่มเติม', 'ระบุชื่อเกมที่อยากแข่ง', 'Custom', 5, TRUE)
ON CONFLICT (id) DO NOTHING;

-- 4. ตาราง game_votes (1 รหัสนักศึกษาโหวตได้หลายเกม เกมละ 1 เสียง)
CREATE TABLE IF NOT EXISTS public.game_votes (
  id               UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id          UUID REFERENCES auth.users(id) ON DELETE SET NULL DEFAULT auth.uid(),
  student_id       VARCHAR(13) NOT NULL,
  game_id          VARCHAR(40) NOT NULL REFERENCES public.games(id),
  custom_game_name VARCHAR(120) DEFAULT '',
  created_at       TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE UNIQUE INDEX IF NOT EXISTS game_votes_student_choice_key
ON public.game_votes (
  student_id,
  game_id,
  (CASE WHEN game_id = 'other'
    THEN lower(regexp_replace(trim(coalesce(custom_game_name, '')), '\s+', ' ', 'g'))
    ELSE '' END)
);

-- 5. RPC สรุปผลโหวตแบบสาธารณะ (ไม่เปิดเผย student_id ของผู้โหวต)
CREATE OR REPLACE FUNCTION public.get_vote_summary()
RETURNS TABLE (
  game_id   VARCHAR(40),
  game_name VARCHAR(100),
  vote_count BIGINT
)
LANGUAGE sql
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT g.id, g.name, COUNT(v.id)::BIGINT AS vote_count
  FROM public.games g
  LEFT JOIN public.game_votes v ON v.game_id = g.id
  WHERE g.is_active = TRUE
  GROUP BY g.id, g.name, g.sort_order
  ORDER BY vote_count DESC, g.sort_order ASC;
$$;

GRANT EXECUTE ON FUNCTION public.get_vote_summary() TO anon, authenticated;

-- 6. เปิด Row Level Security (RLS)
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.registrations ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.games ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.game_votes ENABLE ROW LEVEL SECURITY;

-- Policies: profiles
DROP POLICY IF EXISTS "profiles_select_own_or_admin" ON public.profiles;
CREATE POLICY "profiles_select_own_or_admin" ON public.profiles
  FOR SELECT USING (id = auth.uid() OR public.is_admin());

DROP POLICY IF EXISTS "profiles_update_own" ON public.profiles;
CREATE POLICY "profiles_update_own" ON public.profiles
  FOR UPDATE USING (id = auth.uid())
  WITH CHECK (id = auth.uid() AND role = (SELECT p.role FROM public.profiles p WHERE p.id = auth.uid()));

-- Policies: games (อ่านได้ทุกคน)
DROP POLICY IF EXISTS "games_select_all" ON public.games;
CREATE POLICY "games_select_all" ON public.games
  FOR SELECT USING (TRUE);

-- Policies: registrations
DROP POLICY IF EXISTS "reg_insert_authenticated" ON public.registrations;
CREATE POLICY "reg_insert_authenticated" ON public.registrations
  FOR INSERT WITH CHECK (auth.role() = 'authenticated' AND user_id = auth.uid());

DROP POLICY IF EXISTS "reg_select_own_or_admin" ON public.registrations;
CREATE POLICY "reg_select_own_or_admin" ON public.registrations
  FOR SELECT USING (user_id = auth.uid() OR public.is_admin());

DROP POLICY IF EXISTS "reg_update_admin_only" ON public.registrations;
CREATE POLICY "reg_update_admin_only" ON public.registrations
  FOR UPDATE USING (public.is_admin())
  WITH CHECK (public.is_admin());

-- Policies: game_votes
DROP POLICY IF EXISTS "votes_insert_authenticated" ON public.game_votes;
CREATE POLICY "votes_insert_authenticated" ON public.game_votes
  FOR INSERT WITH CHECK (auth.role() = 'authenticated' AND user_id = auth.uid());

DROP POLICY IF EXISTS "votes_select_own_or_admin" ON public.game_votes;
CREATE POLICY "votes_select_own_or_admin" ON public.game_votes
  FOR SELECT USING (user_id = auth.uid() OR public.is_admin());

-- 7. Private Storage Bucket สำหรับเก็บรูปบัตรนักศึกษา / หน้าแอป UTCC
INSERT INTO storage.buckets (id, name, public)
VALUES ('evidence', 'evidence', FALSE)
ON CONFLICT (id) DO NOTHING;

DROP POLICY IF EXISTS "evidence_upload_own" ON storage.objects;
CREATE POLICY "evidence_upload_own" ON storage.objects
  FOR INSERT WITH CHECK (
    bucket_id = 'evidence'
    AND auth.role() = 'authenticated'
    AND (storage.foldername(name))[1] = auth.uid()::TEXT
  );

DROP POLICY IF EXISTS "evidence_select_own_or_admin" ON storage.objects;
CREATE POLICY "evidence_select_own_or_admin" ON storage.objects
  FOR SELECT USING (
    bucket_id = 'evidence'
    AND ((storage.foldername(name))[1] = auth.uid()::TEXT OR public.is_admin())
  );

-- ============================================================================
-- หลังสร้างบัญชี Admin ผ่าน Authentication -> Users แล้ว ให้รันคำสั่งนี้ 1 ครั้ง
-- (เปลี่ยนอีเมลเป็นอีเมลแอดมินจริงของคุณ):
--
-- UPDATE public.profiles
-- SET role = 'admin'
-- WHERE email = 'your-admin-email@example.com';
-- ============================================================================
