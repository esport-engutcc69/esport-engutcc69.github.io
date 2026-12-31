// ============================================================================
// UTCC Engineering Esports 2026 — Pure-JS Supabase REST/Auth Client
// Zero external CDN dependencies (uses native fetch)
// ============================================================================
(function () {
  const SESSION_KEY = 'utcc_eng_esports_sb_session_v1';

  function cfg() {
    return window.UTCC_BACKEND_CONFIG || {};
  }

  function isEnabled() {
    const c = cfg();
    return Boolean(c.USE_SUPABASE && c.SUPABASE_URL && c.SUPABASE_ANON_KEY);
  }

  function baseUrl() {
    return String(cfg().SUPABASE_URL || '').replace(/\/+$/, '');
  }

  function loadToken() {
    try {
      const raw = localStorage.getItem(SESSION_KEY);
      return raw ? JSON.parse(raw) : null;
    } catch {
      return null;
    }
  }

  function saveToken(session) {
    if (session) localStorage.setItem(SESSION_KEY, JSON.stringify(session));
    else localStorage.removeItem(SESSION_KEY);
  }

  function headers(extra) {
    const c = cfg();
    const tok = loadToken();
    const h = {
      apikey: c.SUPABASE_ANON_KEY,
      'Content-Type': 'application/json'
    };
    if (tok && tok.access_token) {
      h.Authorization = 'Bearer ' + tok.access_token;
    }
    return Object.assign(h, extra || {});
  }

  // session ของนักศึกษาเก็บแยกจากแอดมิน จะได้ไม่เขียนทับกัน
  const STUDENT_KEY = 'utcc_eng_esports_sb_student_v1';

  function loadStudentToken() {
    try { return JSON.parse(localStorage.getItem(STUDENT_KEY)); } catch { return null; }
  }

  function studentHeaders(extra) {
    const tok = loadStudentToken();
    return headers(Object.assign({ Authorization: 'Bearer ' + (tok && tok.access_token) }, extra || {}));
  }

  async function req(path, opts) {
    const res = await fetch(baseUrl() + path, opts);
    const text = await res.text();
    let data = null;
    try { data = text ? JSON.parse(text) : null; } catch { data = text; }
    if (!res.ok) {
      const msg = (data && (data.msg || data.message || data.error_description || data.error)) || ('HTTP ' + res.status);
      throw new Error(msg);
    }
    return data;
  }

  window.UTCC_API = {
    isEnabled,

    // Auth
    async signUp(email, password, displayName) {
      return req('/auth/v1/signup', {
        method: 'POST',
        headers: headers(),
        body: JSON.stringify({ email, password, data: { display_name: displayName || '' } })
      });
    },

    async signIn(email, password) {
      const data = await req('/auth/v1/token?grant_type=password', {
        method: 'POST',
        headers: headers(),
        body: JSON.stringify({ email, password })
      });
      saveToken(data);
      const profile = await this.getMyProfile();
      return { session: data, profile };
    },

    async signOut() {
      const tok = loadToken();
      if (tok && tok.access_token) {
        try {
          await req('/auth/v1/logout', { method: 'POST', headers: headers() });
        } catch { /* ignore logout network errors */ }
      }
      saveToken(null);
    },

    async getMyProfile() {
      const tok = loadToken();
      if (!tok || !tok.user || !tok.user.id) return null;
      const rows = await req(
        '/rest/v1/profiles?id=eq.' + encodeURIComponent(tok.user.id) + '&select=id,email,display_name,student_id,role',
        { method: 'GET', headers: headers() }
      );
      return Array.isArray(rows) && rows[0] ? rows[0] : null;
    },

    getStoredSession: loadToken,

    async ensureSession() {
      const tok = loadStudentToken();
      if (tok && tok.user && tok.expires_at * 1000 > Date.now() + 60000) return;
      const data = await req('/auth/v1/signup', {
        method: 'POST',
        headers: { apikey: cfg().SUPABASE_ANON_KEY, 'Content-Type': 'application/json' },
        body: JSON.stringify({})
      });
      localStorage.setItem(STUDENT_KEY, JSON.stringify(data));
    },

    // Evidence Upload (Private Bucket)
    async uploadEvidence(file) {
      await this.ensureSession();
      const tok = loadStudentToken();
      if (!tok || !tok.user) throw new Error('กรุณาเข้าสู่ระบบก่อนอัปโหลดหลักฐาน');
      const bucket = cfg().EVIDENCE_BUCKET || 'evidence';
      const ext = (file.name.split('.').pop() || 'jpg').toLowerCase().replace(/[^a-z0-9]/g, '');
      const objectPath = tok.user.id + '/' + Date.now() + '.' + ext;
      const res = await fetch(baseUrl() + '/storage/v1/object/' + bucket + '/' + objectPath, {
        method: 'POST',
        headers: {
          apikey: cfg().SUPABASE_ANON_KEY,
          Authorization: 'Bearer ' + tok.access_token,
          'Content-Type': file.type || 'image/jpeg'
        },
        body: file
      });
      if (!res.ok) throw new Error('อัปโหลดรูปหลักฐานไม่สำเร็จ (' + res.status + ')');
      return objectPath;
    },

    async createSignedEvidenceUrl(objectPath, expiresInSec) {
      const bucket = cfg().EVIDENCE_BUCKET || 'evidence';
      const data = await req('/storage/v1/object/sign/' + bucket + '/' + objectPath, {
        method: 'POST',
        headers: headers(),
        body: JSON.stringify({ expiresIn: expiresInSec || 300 })
      });
      return baseUrl() + '/storage/v1' + data.signedURL;
    },

    // Registrations
    async submitRegistration(payload) {
      await this.ensureSession();
      return req('/rest/v1/registrations', {
        method: 'POST',
        headers: studentHeaders({ Prefer: 'return=representation' }),
        body: JSON.stringify(payload)
      });
    },

    async listRegistrations() {
      return req('/rest/v1/registrations?select=*&order=created_at.desc', {
        method: 'GET',
        headers: headers()
      });
    },

    async updateRegistrationStatus(id, status, rejectReason) {
      const tok = loadToken();
      return req('/rest/v1/registrations?id=eq.' + encodeURIComponent(id), {
        method: 'PATCH',
        headers: headers({ Prefer: 'return=representation' }),
        body: JSON.stringify({
          status,
          reject_reason: status === 'rejected' ? (rejectReason || '') : '',
          reviewed_by: tok && tok.user ? tok.user.id : null,
          reviewed_at: new Date().toISOString()
        })
      });
    },

    // สถานะอนุมัติ (คืนค่าแค่สถานะและเหตุผลที่ปฏิเสธ)
    async getRegistrationStatus(studentId) {
      return req('/rest/v1/rpc/get_registration_status', {
        method: 'POST',
        headers: { apikey: cfg().SUPABASE_ANON_KEY, 'Content-Type': 'application/json' },
        body: JSON.stringify({ p_student_id: studentId })
      });
    },

    async getStatusHistory(studentId) {
      return req('/rest/v1/rpc/get_status_history', {
        method: 'POST',
        headers: { apikey: cfg().SUPABASE_ANON_KEY, 'Content-Type': 'application/json' },
        body: JSON.stringify({ p_student_id: studentId })
      });
    },

    // Voting
    async submitVote({ studentId, gameId, customGameName }) {
      await this.ensureSession();
      return req('/rest/v1/game_votes', {
        method: 'POST',
        headers: studentHeaders({ Prefer: 'return=representation' }),
        body: JSON.stringify({
          student_id: studentId,
          game_id: gameId,
          custom_game_name: customGameName || ''
        })
      });
    },

    async getVoteSummary() {
      return req('/rest/v1/rpc/get_vote_summary', {
        method: 'POST',
        headers: headers(),
        body: JSON.stringify({})
      });
    }
  };
})();
