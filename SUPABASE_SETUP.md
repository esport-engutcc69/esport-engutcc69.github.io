# คู่มือเปิดใช้งาน Backend จริงด้วย Supabase (สำหรับ GitHub Pages)

ไฟล์ที่เตรียมไว้ให้ในโปรเจกต์:
- `supabase/schema.sql` — โครงสร้างตาราง, Trigger, RPC สรุปผลโหวต, กฎ RLS แยกสิทธิ์ User/Admin และ Private Bucket `evidence`
- `supabase-config.js` — ไฟล์ใส่ค่า `SUPABASE_URL` และ `SUPABASE_ANON_KEY`

## ขั้นตอนการติดตั้ง (ประมาณ 5–10 นาที)

### 1. สร้างโปรเจกต์บน Supabase
1. สมัครและสร้างโปรเจกต์ใหม่บน Supabase (เลือก Region: **Singapore** เพื่อให้โหลดเร็วในไทย)
2. ตั้งรหัสผ่านฐานข้อมูลและจดเก็บไว้

### 2. รัน SQL Schema & เปิดระบบความปลอดภัย (RLS)
1. เข้าเมนู **SQL Editor** → **New query**
2. คัดลอกเนื้อหาทั้งหมดจากไฟล์ `supabase/schema.sql` ไปวางแล้วกด **Run**
3. ระบบจะสร้างตาราง `profiles`, `registrations`, `games`, `game_votes`, ฟังก์ชัน `get_vote_summary()` และ **Private Bucket** ชื่อ `evidence` ให้อัตโนมัติ

### 3. ตั้งค่า URL สำหรับ GitHub Pages
1. เข้าเมนู **Authentication** → **URL Configuration**
2. ช่อง **Site URL** ใส่ `https://esport-engutcc69.github.io/`
3. ช่อง **Redirect URLs** เพิ่ม `https://esport-engutcc69.github.io/`

### 4. สร้างบัญชี Admin
1. เข้าเมนู **Authentication** → **Users** → **Add user** → **Create new user** (กรอกอีเมลและรหัสผ่านแอดมินจริง)
2. กลับไปที่ **SQL Editor** แล้วรันคำสั่งนี้ (เปลี่ยนอีเมลเป็นของจริง):
   ```sql
   UPDATE public.profiles
   SET role = 'admin'
   WHERE email = 'your-admin-email@example.com';
   ```

### 5. นำ Key มาใส่ใน `supabase-config.js`
1. เข้าเมนู **Project Settings** → **API**
2. คัดลอก **Project URL** และ **anon / public key** *(ห้ามใช้ `service_role` key บนหน้าเว็บ)*
3. วางลงในไฟล์ `supabase-config.js` และเปลี่ยน `USE_SUPABASE: true`
4. Commit & Push ขึ้น GitHub ผ่าน **GitHub Desktop**

## ข้อควรจำด้านความปลอดภัย
- รูปบัตรนักศึกษาและภาพแคปแอป UTCC จะถูกเก็บใน **Private Bucket (`evidence`)** เท่านั้น ไม่เปิดเป็น Public URL
- หน้าแอดมินจะแสดงเมนูได้เฉพาะบัญชีที่มี `role = 'admin'` ในตาราง `profiles` และแม้มีคนแอบเรียก API ตรง ๆ RLS จะบล็อกคำขอทันที
