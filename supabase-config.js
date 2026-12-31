// ============================================================================
// UTCC Engineering Esports 2026 — Backend Configuration (Supabase)
// 1. ตั้งค่า USE_SUPABASE เป็น true เมื่อใส่ค่า URL และ Anon Key ของจริงแล้ว
// 2. Anon Key เปิดเผยฝั่ง Frontend ได้อย่างปลอดภัยเมื่อเปิด RLS ใน schema.sql แล้ว
//    (ห้ามใส่ service_role key ในไฟล์นี้เด็ดขาด!)
// ============================================================================
window.UTCC_BACKEND_CONFIG = {
  USE_SUPABASE: true,
  SUPABASE_URL: 'https://fuiyrmzwndwwzdwqpvfb.supabase.co',
  SUPABASE_ANON_KEY: 'sb_publishable_y8GLteHhjXxNoNaHZxIUgA_yRCj3TYg',
  EVIDENCE_BUCKET: 'evidence'
};
