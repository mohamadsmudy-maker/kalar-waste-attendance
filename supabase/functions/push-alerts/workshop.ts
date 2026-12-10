// supabase/functions/push-alerts/workshop.ts
//
// 🔧 ئاگادارکردنەوەی وەرشە (بێ Supabase، بۆ تاقیکردنەوە):
//   • کێشەی نوێ ڕاپۆرت کرا (ژمارەی کێشە کراوەکان زیادی کرد) ← تەنها بەرپرسانی وەرشە (ئەدمین «repairs» ـی خۆی هەیە)
//   • گۆڕینی زەیتی ئۆتۆمبێلێک نزیک بووەوە (≤ ٥٠٠ کم) ← بەرپرسانی وەرشە و ئەدمین
import type { Alert } from "./weekly.ts";

export type WorkshopData = { open: number; oil: string[] };

export function workshopAlerts(before: WorkshopData | null, now: WorkshopData): { staff: Alert[]; admin: Alert[] } {
  if (!before) return { staff: [], admin: [] };
  const staff: Alert[] = [], admin: Alert[] = [];
  if (now.open > before.open) {
    const n = now.open - before.open;
    staff.push({
      key: "ws_open",
      title: "کێشەی نوێی ئۆتۆمبێل",
      body: n === 1 ? `کێشەیەکی نوێ ڕاپۆرت کرا • کۆی کراوە: ${now.open}` : `${n} کێشەی نوێ • کۆی کراوە: ${now.open}`,
    });
  }
  const fresh = now.oil.filter((v) => !before.oil.includes(v));
  if (fresh.length) {
    const a = { key: "ws_oil", title: "کاتی گۆڕینی زەیت", body: `${fresh.join("، ")}: کەمتر لە ٥٠٠ کم ماوە` };
    staff.push(a);
    admin.push(a);
  }
  return { staff, admin };
}
