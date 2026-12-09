// supabase/functions/push-alerts/weekly.ts
//
// 📊 کورتەی هەفتە: کەی بنێردرێت و دەقەکەی چییە (بێ Supabase، بۆ تاقیکردنەوە).

export type Alert = { key: string; title: string; body: string };

const fmt = (n: number) => Math.round(n).toString().replace(/\B(?=(\d{3})+(?!\d))/g, ",");

export type Weekly = {
  from: string; to: string; present: number; absent: number;
  top_absent: { name: string; days: number }[];
  deductions: number; deduction_count: number; overtime_count: number; leaves: number; complaints: number;
};

/** دەقی ئاگادارکردنەوەی کورتەی هەفتە */
export function weeklyAlert(w: Weekly): Alert {
  const dm = (d: string) => { const [, m, day] = d.split("-").map(Number); return `${day}/${m}`; };
  const total = w.present + w.absent;
  const lines = [
    total === 0
      ? "هیچ ئامادەبوونێک تۆمار نەکراوە"
      : `ئامادەبوون: ${Math.round((w.present / total) * 100)}٪ (${fmt(w.present)} ئامادە، ${fmt(w.absent)} ئامادەنەبوو)`,
  ];
  if (w.top_absent.length) {
    lines.push("زۆرترین ئامادەنەبوون: " + w.top_absent.slice(0, 3).map((x) => `${x.name} (${x.days})`).join("، "));
  }
  const extra = [
    w.deduction_count ? `لێبڕین: ${w.deduction_count} (${fmt(w.deductions)} د.)` : "",
    w.overtime_count ? `ئیزافی: ${w.overtime_count}` : "",
    w.leaves ? `مۆڵەت: ${w.leaves}` : "",
    w.complaints ? `سکاڵا: ${w.complaints}` : "",
  ].filter(Boolean);
  if (extra.length) lines.push(extra.join(" • "));
  return { key: "weekly", title: `📊 کورتەی هەفتە (${dm(w.from)} – ${dm(w.to)})`, body: lines.join("\n") };
}

/** هەینی، دوای ٦ی ئێوارەی عێراق، و ئەمڕۆ هێشتا نەنێردراوە؟ → ڕێکەوتی ئەمڕۆ */
export function weeklyDue(now: Date, lastSent: string | null): string | null {
  const iq = new Date(now.getTime() + 3 * 3600 * 1000);
  const today = iq.toISOString().slice(0, 10);
  if (iq.getUTCDay() !== 5 || iq.getUTCHours() < 18 || lastSent === today) return null;
  return today;
}

