// 로그인한 사용자만 GPT를 호출할 수 있게 하는 서버 함수 (Vercel Serverless)
// 환경변수: OPENAI_API_KEY, SUPABASE_URL, SUPABASE_PUBLISHABLE_KEY, OPENAI_MODEL(선택)

export const config = { maxDuration: 60 };

const MAX_MESSAGES = 30;
const MAX_CHARS = 150000;

export default async function handler(req, res) {
  if (req.method !== 'POST') return res.status(405).json({ error: 'POST만 허용됩니다.' });

  const { SUPABASE_URL, OPENAI_API_KEY } = process.env;
  const SUPABASE_KEY = process.env.SUPABASE_PUBLISHABLE_KEY || process.env.SUPABASE_ANON_KEY;
  const model = process.env.OPENAI_MODEL || 'gpt-4.1';
  if (!SUPABASE_URL || !SUPABASE_KEY || !OPENAI_API_KEY) {
    return res.status(500).json({ error: '서버 환경변수가 설정되지 않았습니다.' });
  }

  // 1) Supabase 로그인 토큰 확인
  const token = (req.headers.authorization || '').replace(/^Bearer\s+/i, '');
  if (!token) return res.status(401).json({ error: '로그인이 필요합니다.' });

  let user;
  try {
    const r = await fetch(`${SUPABASE_URL}/auth/v1/user`, {
      headers: { Authorization: `Bearer ${token}`, apikey: SUPABASE_KEY }
    });
    if (!r.ok) return res.status(401).json({ error: '로그인이 만료되었습니다. 다시 로그인해 주세요.' });
    user = await r.json();
  } catch (e) {
    return res.status(502).json({ error: '로그인 확인에 실패했습니다.' });
  }

  // 2) 관리자가 승인한 사용자인지 확인 (Supabase is_approved 함수)
  try {
    const r = await fetch(`${SUPABASE_URL}/rest/v1/rpc/is_approved`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', apikey: SUPABASE_KEY, Authorization: `Bearer ${token}` },
      body: '{}'
    });
    const ok = r.ok ? await r.json() : false;
    if (ok !== true) return res.status(403).json({ error: '아직 관리자 승인이 나지 않은 계정입니다.' });
  } catch (e) {
    return res.status(502).json({ error: '승인 여부 확인에 실패했습니다.' });
  }

  // 3) 요청 검사
  const messages = req.body && req.body.messages;
  if (!Array.isArray(messages) || !messages.length || messages.length > MAX_MESSAGES) {
    return res.status(400).json({ error: '잘못된 요청입니다.' });
  }
  let total = 0, images = 0;
  const IMG_URL = /^data:image\/(png|jpe?g|webp|gif);base64,/;
  for (const m of messages) {
    if (!m || !['system', 'user', 'assistant'].includes(m.role)) {
      return res.status(400).json({ error: '잘못된 메시지 형식입니다.' });
    }
    if (typeof m.content === 'string') { total += m.content.length; continue; }
    // 사용자 메시지에 한해 글+이미지 묶음 허용 (이미지 해석용)
    if (m.role !== 'user' || !Array.isArray(m.content)) {
      return res.status(400).json({ error: '잘못된 메시지 형식입니다.' });
    }
    for (const part of m.content) {
      if (part && part.type === 'text' && typeof part.text === 'string') total += part.text.length;
      else if (part && part.type === 'image_url' && IMG_URL.test(part.image_url?.url || '')) images++;
      else return res.status(400).json({ error: '잘못된 메시지 형식입니다.' });
    }
  }
  if (images > 4) return res.status(400).json({ error: '이미지는 한 번에 4장까지 보낼 수 있습니다.' });
  if (total > MAX_CHARS) return res.status(400).json({ error: '입력이 너무 깁니다.' });

  // 4) OpenAI 호출
  const body = { model, messages };
  // 최신 추론 모델은 temperature를 받지 않으므로 gpt-4 계열에만 보냄
  if (/^gpt-4/i.test(model)) body.temperature = 0.7;

  try {
    const r = await fetch('https://api.openai.com/v1/chat/completions', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json', Authorization: `Bearer ${OPENAI_API_KEY}` },
      body: JSON.stringify(body)
    });
    const j = await r.json().catch(() => ({}));
    if (!r.ok) {
      return res.status(r.status).json({ error: (j.error && j.error.message) || `OpenAI 오류 (${r.status})` });
    }
    const text = (j.choices?.[0]?.message?.content || '').trim();
    return res.status(200).json({ text, model });
  } catch (e) {
    return res.status(502).json({ error: 'OpenAI 연결에 실패했습니다.' });
  }
}
