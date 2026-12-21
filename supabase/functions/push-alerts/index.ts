// supabase/functions/push-alerts/index.ts
//
// 🔔 ئاگادارکردنەوەی Firebase بۆ مۆبایلی ئەدمین و بەرپرسانی وەرشە (تەنانەت کاتێک ئەپەکە داخراوە).
// pg_cron هەر ٢ خولەک جارێک بانگی دەکات (بڕوانە migrations/20261208000000_push.sql).
//
// هەمان یاسای ئەپەکە (AdminAlerts.diff): تەنها کاتێک ژمارەیەک زیاد بووە ئاگادار دەکاتەوە.
// یەکەم جار هیچ نانێرێت، تەنها ژمارەکان پاشەکەوت دەکات.
//
// نهێنییەکان (Supabase → Edge Functions → Secrets):
//   FCM_SERVICE_ACCOUNT  = هەموو ناوەڕۆکی فایلی JSON ـی service account ـی Firebase
//   (SUPABASE_URL و SUPABASE_SERVICE_ROLE_KEY خۆیان هەن)
//
// 🔧 بەرپرسانی وەرشە: کێشەی نوێ و نزیکبوونەوەی گۆڕینی زەیت (workshop.ts).
//
// 📅 ڕۆژی ١ی هەر مانگێک دوای ٩ی بەیانی کورتەی مانگی پێشوو دەنێرێت (monthly_report_data).
// 📊 هەروەها هەموو هەینییەک دوای کاتژمێر ٦ی ئێوارە (کاتی عێراق) کورتەی هەفتە دەنێرێت (weekly_report_data).
//
// Deploy:  supabase functions deploy push-alerts --no-verify-jwt
// 🔒 تەنها کاتێک سەرپەڕەی x-cron-key = push_state.cron_key بێت کار دەکات (migrations/20270123000000_hardening.sql).
import { createClient } from "npm:@supabase/supabase-js@2";
import { type Alert, type Weekly, weeklyAlert, weeklyDue } from "./weekly.ts";
import { type Monthly, monthlyAlert, monthlyDue } from "./monthly.ts";
import { type WorkshopData, workshopAlerts } from "./workshop.ts";

const LABELS: Record<string, string> = {
  accounts: "داواکاریی ئەکاونتی نوێ",
  devices: "داوای ڕێگەپێدانی مۆبایلی نوێ",
  requests: "داواکاریی نوێی چاودێر",
  leaves: "داوای مۆڵەتی نوێ",
  overtime: "ئیزافیی نوێ بۆ پەسەندکردن",
  faces: "وێنەی سەرەکیی نوێ",
  complaints: "سکاڵای نوێی هاووڵاتی",
  repairs: "سەیارە پێویستی بە چاککردنەوەیە",
  mocked: "GPSی ساختە",
  missed_checks: "پشکنینی لەناکاو وەڵام نەدرایەوە",
  gps_off: "لۆکەیشن کوژێنرایەوە لە کاتی کاردا",
  together: "دوو مۆبایل پێکەوە",
  silent: "کرێکار ماوەیەکی زۆر بێ شوێنە",
  outside: "کرێکار لە دەرەوەی ناوچەی کارە",
  expiring: "بەڵگەنامەیەک خەریکە بەسەردەچێت",
};

const groupOf = (k: string) =>
  ["mocked", "missed_checks", "gps_off", "together", "silent", "outside"].includes(k) ? "field" : k;

/** هەمان AdminAlerts.diff ـی ئەپەکە */
function diff(
  before: { counts: Record<string, number>; ns: string[] } | null,
  counts: Record<string, number>,
  ns: string[],
): Alert[] {
  if (!before) return [];
  const out: Alert[] = [];
  for (const k of Object.keys(LABELS)) {
    const c = counts[k] ?? 0, was = before.counts[k] ?? 0;
    if (c <= was) continue;
    const n = c - was;
    out.push({
      key: k,
      title: LABELS[k],
      body: n === c
        ? (c === 1 ? "یەک دانە چاوەڕێی تۆیە" : `${c} دانە چاوەڕێی تۆن`)
        : `${n} دانەی نوێ • کۆی چاوەڕوان: ${c}`,
    });
  }
  const fresh = ns.filter((t) => !before.ns.includes(t));
  if (fresh.length) out.push({ key: "not_submitted", title: "ئامادەنەبوون نەنێردراوە", body: fresh.join("\n") });
  return out;
}

// ── OAuth بۆ Firebase (JWT ـی RS256 بە کلیلی service account) ─────────
const b64url = (data: Uint8Array | string) => {
  const bytes = typeof data === "string" ? new TextEncoder().encode(data) : data;
  let s = "";
  for (const b of bytes) s += String.fromCharCode(b);
  return btoa(s).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
};

async function accessToken(sa: { client_email: string; private_key: string; token_uri?: string }) {
  const now = Math.floor(Date.now() / 1000);
  const tokenUri = sa.token_uri ?? "https://oauth2.googleapis.com/token";
  const head = b64url(JSON.stringify({ alg: "RS256", typ: "JWT" }));
  const claims = b64url(JSON.stringify({
    iss: sa.client_email,
    scope: "https://www.googleapis.com/auth/firebase.messaging",
    aud: tokenUri,
    iat: now,
    exp: now + 3600,
  }));
  const pem = sa.private_key.replace(/-----[^-]+-----/g, "").replace(/\s+/g, "");
  const der = Uint8Array.from(atob(pem), (c) => c.charCodeAt(0));
  const key = await crypto.subtle.importKey(
    "pkcs8", der, { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" }, false, ["sign"],
  );
  const sig = new Uint8Array(
    await crypto.subtle.sign("RSASSA-PKCS1-v1_5", key, new TextEncoder().encode(`${head}.${claims}`)),
  );
  const res = await fetch(tokenUri, {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion: `${head}.${claims}.${b64url(sig)}`,
    }),
  });
  const j = await res.json();
  if (!res.ok || !j.access_token) throw new Error(`oauth: ${res.status} ${JSON.stringify(j)}`);
  return j.access_token as string;
}

Deno.serve(async (req: Request) => {
  const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, {
    auth: { persistSession: false },
  });
  // 🔒 تەنها pg_cron: کلیلەکە لە push_state ـە (کلاینت ناتوانێت بیخوێنێتەوە)
  const { data: keyRow } = await db.from("push_state").select("cron_key").eq("id", 1).maybeSingle();
  const want = keyRow?.cron_key as string | undefined;
  if (!want || req.headers.get("x-cron-key") !== want) {
    return new Response(JSON.stringify({ error: "forbidden" }), {
      status: 401,
      headers: { "Content-Type": "application/json" },
    });
  }
  const save = (patch: Record<string, unknown>) =>
    db.from("push_state").update({ ...patch, last_run: new Date().toISOString() }).eq("id", 1);

  try {
    const { data, error } = await db.rpc("admin_alerts_data");
    if (error) throw new Error(`admin_alerts_data: ${error.message}`);
    const counts: Record<string, number> = {};
    for (const k of Object.keys(LABELS)) counts[k] = Number(data?.[k] ?? 0);
    const ns: string[] = (data?.not_submitted ?? []).map(String);

    const { data: st } = await db.from("push_state").select("counts, not_submitted, weekly_sent, monthly_sent, workshop, items_at").eq("id", 1)
      .maybeSingle();
    const before = st?.counts ? { counts: st.counts, ns: (st.not_submitted ?? []) as string[] } : null;
    const alerts = diff(before, counts, ns);

    // 📊 کورتەی هەفتە
    const weeklyDue_ = weeklyDue(new Date(), st?.weekly_sent ?? null);
    // تەنها کاتێک ڕاپۆرتەکە بە سەرکەوتوویی دروست کرا «نێردرا» تۆمار دەکرێت؛ ئەگەر نا لە خولی دواتر هەوڵ دەدرێتەوە
    let weeklyDay: string | null = null;
    if (weeklyDue_) {
      const { data: wk, error: we } = await db.rpc("weekly_report_data");
      if (we) console.error("weekly", we.message);
      else if (wk) {
        alerts.push(weeklyAlert(wk as Weekly));
        weeklyDay = weeklyDue_;
      }
    }

    // 📅 کورتەی مانگ (ڕۆژی ١ی مانگ)
    const monthlyDue_ = monthlyDue(new Date(), st?.monthly_sent ?? null);
    let monthlyDay: string | null = null;
    if (monthlyDue_) {
      const { data: mo, error: me } = await db.rpc("monthly_report_data");
      if (me) console.error("monthly", me.message);
      else if (mo) {
        alerts.push(monthlyAlert(mo as Monthly));
        monthlyDay = monthlyDue_;
      }
    }

    // 🔧 وەرشە
    const { data: wd, error: wErr } = await db.rpc("workshop_alerts_data");
    if (wErr) console.error("workshop", wErr.message);
    const list = (v: unknown) => ((v ?? []) as unknown[]).map(String);
    const ws: WorkshopData | null = wd
      ? { open: Number(wd.open ?? 0), oil: list(wd.oil), low: list(wd.low), fuel: list(wd.fuel), repeat: list(wd.repeat) }
      : null;
    const wsAlerts = ws
      ? workshopAlerts((st?.workshop as WorkshopData | null) ?? null, ws)
      : { staff: [], admin: [], store: [] };
    const wsSave = ws ? { workshop: ws } : {};

    // 📦 کارمەند: کەرەستەی پێدراو یان گەڕێنراوە لە مەخزەنەوە
    const itemsSince = (st?.items_at as string | null) ?? null;
    const { data: ip, error: iErr } = await db.rpc("worker_item_pushes", { p_since: itemsSince });
    if (iErr) console.error("items", iErr.message);
    const items = (ip ?? []) as { user_id: string; title: string; body: string; at: string }[];
    const itemsAt = items.length ? items[items.length - 1].at : (itemsSince ?? new Date().toISOString());

    const raw = Deno.env.get("FCM_SERVICE_ACCOUNT");
    if (!raw) {
      await save({ counts, not_submitted: ns, ...wsSave, fcm_ok: false, last_error: "FCM_SERVICE_ACCOUNT دانەنراوە" });
      return Response.json({ ok: false, error: "FCM_SERVICE_ACCOUNT missing" });
    }
    const sa = JSON.parse(raw);
    const token = await accessToken(sa); // کلیلەکە دروستە؟ (fcm_ok)

    let sent = 0, removed = 0;
    const url = `https://fcm.googleapis.com/v1/projects/${sa.project_id}/messages:send`;
    const dead = new Set<string>();
    const push = async (r: { token: string }, a: Alert) => {
      if (dead.has(r.token)) return;
      const res = await fetch(url, {
        method: "POST",
        headers: { Authorization: `Bearer ${token}`, "Content-Type": "application/json" },
        body: JSON.stringify({
          message: {
            token: r.token,
            notification: { title: a.title, body: a.body },
            data: { key: a.key },
            android: {
              priority: "high",
              notification: { channel_id: "admin_alerts", tag: a.key, sound: "default" },
            },
          },
        }),
      });
      if (res.ok) {
        sent++;
        return;
      }
      const err = await res.text();
      // مۆبایلەکە ئەپەکەی سڕیوەتەوە یان تۆکن کۆن بووە
      if (res.status === 404 || err.includes("UNREGISTERED")) {
        await db.from("push_tokens").delete().eq("token", r.token);
        dead.add(r.token);
        removed++;
        return;
      }
      console.error("fcm", res.status, err);
    };

    if (alerts.length || wsAlerts.staff.length || wsAlerts.admin.length || wsAlerts.store.length) {
      // تەنها تۆکنی ئەدمین، بەرپرسانی وەرشە و مەخزەندارانی ئێستا
      const { data: rows } = await db.from("push_tokens").select("token, user_id, off_groups");
      const { data: people } = await db.from("profiles").select("id, role, workshop, store_keeper")
        .or("role.eq.admin,and(role.in.(supervisor,worker),workshop.eq.true),and(role.in.(supervisor,worker),store_keeper.eq.true)");
      const who = new Map((people ?? []).map((p) => [p.id, p]));
      for (const r of rows ?? []) {
        const p = who.get(r.user_id);
        if (!p) continue;
        const off = new Set<string>(r.off_groups ?? []);
        const list = p.role === "admin"
          ? [...alerts.filter((a) => !off.has(groupOf(a.key))), ...wsAlerts.admin]
          : [...(p.workshop ? wsAlerts.staff : []), ...(p.store_keeper ? wsAlerts.store : [])];
        for (const a of list) await push(r, a);
      }
    }

    if (items.length) {
      const users = [...new Set(items.map((i) => i.user_id))];
      const { data: toks } = await db.from("push_tokens").select("token, user_id").in("user_id", users);
      for (const it of items) {
        for (const r of (toks ?? []).filter((t) => t.user_id === it.user_id)) {
          await push(r, { key: `item-${it.at}`, title: it.title, body: it.body });
        }
      }
    }

    // 🗺️ ئاگادارکردنەوەی تاکەکەسی لە داتابەیسەوە (بۆ نموونە: «هێشتا ٤ کۆڵان ماوە» بۆ شۆفێر)
    const { data: ob, error: oErr } = await db.rpc("push_outbox_take");
    if (oErr) console.error("outbox", oErr.message);
    const outbox = (ob ?? []) as { user_id: string; key: string; title: string; body: string }[];
    if (outbox.length) {
      const users = [...new Set(outbox.map((o) => o.user_id))];
      const { data: toks } = await db.from("push_tokens").select("token, user_id").in("user_id", users);
      for (const o of outbox) {
        for (const r of (toks ?? []).filter((t) => t.user_id === o.user_id)) {
          await push(r, { key: o.key, title: o.title, body: o.body });
        }
      }
    }

    await save({
      counts, not_submitted: ns, ...wsSave, fcm_ok: true, last_error: null, items_at: itemsAt,
      ...(weeklyDay ? { weekly_sent: weeklyDay } : {}),
      ...(monthlyDay ? { monthly_sent: monthlyDay } : {}),
    });
    return Response.json({ ok: true, alerts: alerts.length, workshop: wsAlerts.staff.length, outbox: outbox.length, sent, removed });
  } catch (e) {
    const msg = String(e instanceof Error ? e.message : e).slice(0, 500);
    console.error(msg);
    await save({ fcm_ok: false, last_error: msg });
    return Response.json({ ok: false, error: msg }, { status: 500 });
  }
});
