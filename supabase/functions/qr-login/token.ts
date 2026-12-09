// supabase/functions/qr-login/token.ts
//
// QR ی سەر کارت: "KWA1:" + ٣٢ پیتی base64url. تەنها hash ـی sha256 لە داتابەیس هەیە.

/** دەقی QR → نیشانە، یان null ئەگەر شێوەکەی هەڵە بێت */
export function parseQr(raw: unknown): string | null {
  const s = String(raw ?? "").trim();
  const m = /^KWA1:([A-Za-z0-9_-]{32})$/.exec(s);
  return m ? m[1] : null;
}

export async function sha256Hex(s: string): Promise<string> {
  const d = await crypto.subtle.digest("SHA-256", new TextEncoder().encode(s));
  return [...new Uint8Array(d)].map((b) => b.toString(16).padStart(2, "0")).join("");
}
