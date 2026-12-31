# UTCC Engineering Esports 2026 — Phase 1: Registration & Game Voting

เว็บไซต์จัดการแข่งขันอีสปอร์ตประจำ **คณะวิศวกรรมศาสตร์ มหาวิทยาลัยหอการค้าไทย (UTCC)** เฟสแรก (ลงทะเบียนยืนยันตัวตน & โหวตเกม)

## วิธีเปิดใช้งาน
เปิดไฟล์ `index.html` ด้วยเว็บเบราว์เซอร์ (Chrome, Edge, Safari) ได้ทันทีโดยไม่ต้องติดตั้งแพ็กเกจเพิ่มเติม ระบบจะจำลองข้อมูลเริ่มต้น (Mock Data) และบันทึกทุกการแก้ไขไว้ใน `localStorage`

- **Reset Demo Data:** กดปุ่ม **"รีเซ็ตข้อมูลตัวอย่าง (Demo)"** ในหน้าแอดมิน เพื่อคืนค่าข้อมูลเริ่มต้นได้ตลอดเวลา

## Design System
- **Style:** Minimalist / Clean UI พร้อมเอฟเฟกต์สีเทาโปร่งแสง (Translucent Gray + `backdrop-filter: blur`)
- **Accent Color:** สีแดงเลือดหมู (Burgundy `#800020`) สำหรับปุ่ม CTA หลัก สถานะที่เลือก และจุดเน้นสำคัญ

## โครงสร้างฐานข้อมูล (Database Schema) สำหรับต่อยอดหลังบ้านจริง

แนะนำใช้ **PostgreSQL** หรือ **SQLite / MySQL** คู่กับ Object Storage (เช่น S3 / Cloudflare R2 / Supabase Storage) สำหรับเก็บรูปหลักฐาน

```sql
-- 1. นักศึกษาที่ลงทะเบียนยืนยันตัวตน
CREATE TABLE registrations (
  id              UUID PRIMARY KEY,
  student_id      VARCHAR(12) UNIQUE NOT NULL,
  full_name       VARCHAR(150) NOT NULL,
  nickname        VARCHAR(60) NOT NULL,
  year_level      SMALLINT NOT NULL CHECK (year_level BETWEEN 1 AND 4),
  major           VARCHAR(120) NOT NULL,
  contact_type    VARCHAR(20) NOT NULL,        -- 'Discord' | 'Line' | 'IG'
  contact_handle  VARCHAR(100) NOT NULL,
  evidence_url    TEXT NOT NULL,               -- path ใน Object Storage
  status          VARCHAR(20) NOT NULL DEFAULT 'pending', -- 'pending' | 'approved' | 'rejected'
  reject_reason   TEXT,
  reviewed_by     UUID REFERENCES admins(id),
  reviewed_at     TIMESTAMPTZ,
  created_at      TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 2. ตัวเลือกเกมที่เปิดให้โหวต
CREATE TABLE games (
  id          VARCHAR(40) PRIMARY KEY,         -- 'valorant', 'rov', 'apex', 'fconline', 'other'
  name        VARCHAR(100) NOT NULL,
  genre       VARCHAR(80),
  platform    VARCHAR(30),                     -- 'PC' | 'Mobile' | 'Custom'
  is_active   BOOLEAN NOT NULL DEFAULT TRUE
);

-- 3. ผลโหวตเกม (1 รหัสนักศึกษา โหวตได้ 1 ครั้ง)
CREATE TABLE game_votes (
  id               UUID PRIMARY KEY,
  student_id       VARCHAR(12) UNIQUE NOT NULL,
  game_id          VARCHAR(40) NOT NULL REFERENCES games(id),
  custom_game_name VARCHAR(120),               -- ใช้เมื่อ game_id = 'other'
  created_at       TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 4. ผู้ดูแลระบบ (Admin)
CREATE TABLE admins (
  id            UUID PRIMARY KEY,
  email         VARCHAR(150) UNIQUE NOT NULL,
  password_hash TEXT NOT NULL,
  display_name  VARCHAR(100) NOT NULL,
  role          VARCHAR(30) NOT NULL DEFAULT 'staff',
  created_at    TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
```

### หมายเหตุสำหรับการขึ้นระบบจริง (Production)
- ย้ายรูปหลักฐานจาก Data URL ไปเก็บใน **private bucket** และเปิดดูผ่าน **signed URL** ที่มีอายุสั้น
- จำกัดสิทธิ์หน้า **Admin Dashboard** ด้วย JWT / Session Auth และ RBAC
- ปรับปรุงระบบโหวตให้ตรวจสอบว่า `student_id` มีสถานะ `approved` ในตาราง `registrations` ก่อนบันทึกคะแนน
