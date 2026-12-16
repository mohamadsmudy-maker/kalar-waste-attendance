// supabase/functions/push-alerts/monthly.ts
//
// 📅 کورتەی مانگانە: کەی بنێردرێت و دەقەکەی چییە (بێ Supabase، بۆ تاقیکردنەوە).

import type { Alert } from "./weekly.ts";

const fmt = (n: number) => Math.round(n).toString().replace(/\B(?=(\d{3})+(?!\d))/g, ",");

export type Monthly = {
  from: string; to: string; present: number; absent: number;
  top_absent: { name: string; days: number }[];
  deductions: number; deduction_count: number; overtime_count: number; leaves: number; complaints: number;
  repairs: number; repair_cost: number; fuel_liters: number; fuel_cost: number;
  store_out: number; store_in_cost: number;
};

/** دەقی ئاگادارکردنەوەی کورتەی مانگ */
export function monthlyAlert(m: Monthly): Alert {
  const [y, mo] = m.from.split("-").map(Number);
  const total = m.present + m.absent;
  const lines = [
    total === 0
      ? "هیچ ئامادەبوونێک تۆمار نەکراوە"
      : `ئامادەبوون: ${Math.round((m.present / total) * 100)}٪ (${fmt(m.present)} ئامادە، ${fmt(m.absent)} ئامادەنەبوو)`,
  ];
  if (m.top_absent.length) {
    lines.push("زۆرترین ئامادەنەبوون: " + m.top_absent.slice(0, 3).map((x) => `${x.name} (${x.days})`).join("، "));
  }
  const people = [
    m.deduction_count ? `لێبڕین: ${m.deduction_count} (${fmt(m.deductions)} د.)` : "",
    m.overtime_count ? `ئیزافی: ${m.overtime_count}` : "",
    m.leaves ? `مۆڵەت: ${m.leaves}` : "",
    m.complaints ? `سکاڵا: ${m.complaints}` : "",
  ].filter(Boolean);
  if (people.length) lines.push(people.join(" • "));
  const things = [
    m.repairs ? `چاککردنەوە: ${m.repairs} (${fmt(m.repair_cost)} د.)` : "",
    m.fuel_liters ? `سووتەمەنی: ${fmt(m.fuel_liters)} لیتر (${fmt(m.fuel_cost)} د.)` : "",
    m.store_out ? `دانی مەخزەن: ${fmt(m.store_out)}` : "",
    m.store_in_cost ? `کڕینی مەخزەن: ${fmt(m.store_in_cost)} د.` : "",
  ].filter(Boolean);
  if (things.length) lines.push(things.join(" • "));
  return { key: "monthly", title: `📅 کورتەی مانگی ${mo}/${y}`, body: lines.join("\n") };
}

/** ڕۆژی ١ی مانگ، دوای ٩ی بەیانی عێراق، و ئەم مانگە هێشتا نەنێردراوە؟ → ڕێکەوتی ئەمڕۆ */
export function monthlyDue(now: Date, lastSent: string | null): string | null {
  const iq = new Date(now.getTime() + 3 * 3600 * 1000);
  const today = iq.toISOString().slice(0, 10);
  if (iq.getUTCDate() !== 1 || iq.getUTCHours() < 9 || lastSent === today) return null;
  return today;
}
