// supabase/functions/qr-login/index.ts
//
// 🔳 چوونەژوورەوەی کرێکار بە QR ی سەر کارتەکەی.
// ئەپەکە QR ـەکە دەنێرێت ← ئەگەر hash ـەکەی لە login_qr دا بێت (کرێکاری چالاک)، token_hash ـێکی
// یەکجاری دەگەڕێنێتەوە کە ئەپەکە بە verifyOTP دەیکاتە session. هیچ ئیمەیڵێک نانێردرێت.
// قفڵی مۆبایل و سێلفی دوای چوونەژوورەوە وەک خۆیان دەپشکنرێن.
//
// Deploy:  supabase functions deploy qr-login --no-verify-jwt
import { createClient } from "npm:@supabase/supabase-js@2";
import { parseQr, sha256Hex } from "./token.ts";

const json = (body: unknown, status = 200) => Response.json(body, { status });

Deno.serve(async (req) => {
  if (req.method !== "POST") return json({ error: "method" }, 405);
  const body = await req.json().catch(() => ({}));
  const tok = parseQr(body?.qr);
  if (!tok) return json({ error: "invalid" }, 400);

  const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, {
    auth: { persistSession: false },
  });
  const { data, error } = await db.rpc("qr_login_lookup", { p_hash: await sha256Hex(tok) });
  if (error) {
    console.error("lookup", error.message);
    return json({ error: "server" }, 500);
  }
  const email = data?.[0]?.email as string | undefined;
  if (!email) return json({ error: "invalid" }, 401);

  const { data: link, error: le } = await db.auth.admin.generateLink({ type: "magiclink", email });
  const hash = link?.properties?.hashed_token;
  if (le || !hash) {
    console.error("link", le?.message);
    return json({ error: "server" }, 500);
  }
  return json({ token_hash: hash });
});
