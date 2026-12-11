// supabase/functions/push-alerts/workshop.ts
//
// 🔧 ئاگادارکردنەوەی وەرشە، مەخزەن و گاز (بێ Supabase، بۆ تاقیکردنەوە):
//   • کێشەی نوێ ڕاپۆرت کرا (ژمارەی کێشە کراوەکان زیادی کرد) ← تەنها بەرپرسانی وەرشە (ئەدمین «repairs» ـی خۆی هەیە)
//   • گۆڕینی زەیتی ئۆتۆمبێلێک نزیک بووەوە (≤ ٥٠٠ کم) ← بەرپرسانی وەرشە و ئەدمین
//   • چاکردنەوەی دووبارە (هەمان کار لە ٣٠ ڕۆژدا) ← بەرپرسانی وەرشە و ئەدمین
//   • کەرەستەیەک لە کەمترین بڕ کەمتر بوو ← مەخزەندار و ئەدمین
//   • گازی نائاسایی ← تەنها ئەدمین
import type { Alert } from "./weekly.ts";

export type WorkshopData = { open: number; oil: string[]; low?: string[]; fuel?: string[]; repeat?: string[] };
export type WorkshopAlerts = { staff: Alert[]; admin: Alert[]; store: Alert[] };

const FUEL: Record<string, string> = {
  twice: "دوو جار لە یەک ڕۆژدا",
  short: "دووبارە دوای کەمتر لە ٢٠ کم",
  high: "مەسرەفی زۆر لە ئاستی ئاسایی",
};

// هەر تۆمارێک: "id|ئۆتۆمبێل|...": تەنها ئەوانەی پێشتر نەبوون
const fresh = (before: string[] | undefined, now: string[] | undefined) =>
  before === undefined ? [] : (now ?? []).filter((x) => !before.includes(x));

export function workshopAlerts(before: WorkshopData | null, now: WorkshopData): WorkshopAlerts {
  const out: WorkshopAlerts = { staff: [], admin: [], store: [] };
  if (!before) return out;
  if (now.open > before.open) {
    const n = now.open - before.open;
    out.staff.push({
      key: "ws_open",
      title: "کێشەی نوێی ئۆتۆمبێل",
      body: n === 1 ? `کێشەیەکی نوێ ڕاپۆرت کرا • کۆی کراوە: ${now.open}` : `${n} کێشەی نوێ • کۆی کراوە: ${now.open}`,
    });
  }
  const oil = now.oil.filter((v) => !before.oil.includes(v));
  if (oil.length) {
    const a = { key: "ws_oil", title: "کاتی گۆڕینی زەیت", body: `${oil.join("، ")}: کەمتر لە ٥٠٠ کم ماوە` };
    out.staff.push(a);
    out.admin.push(a);
  }
  for (const r of fresh(before.repeat, now.repeat)) {
    const [id, vehicle, title, gap] = r.split("|");
    const a = { key: `ws_rep_${id}`, title: "چاکردنەوەی دووبارە", body: `${vehicle}: ${title} • ${gap} ڕۆژ دوای جاری پێشوو` };
    out.staff.push(a);
    out.admin.push(a);
  }
  const low = fresh(before.low, now.low);
  if (low.length) {
    const a = { key: "st_low", title: "کەرەستە کەم بووەتەوە", body: `${low.join("، ")}: لە کەمترین بڕ کەمترە` };
    out.store.push(a);
    out.admin.push(a);
  }
  for (const f of fresh(before.fuel, now.fuel)) {
    const [id, vehicle, kind, liters] = f.split("|");
    out.admin.push({ key: `fuel_${id}`, title: "⛽ گازی نائاسایی", body: `${vehicle}: ${Number(liters)} لیتر • ${FUEL[kind] ?? kind}` });
  }
  return out;
}
