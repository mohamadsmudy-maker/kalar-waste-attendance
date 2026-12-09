// node --experimental-strip-types supabase/functions/push-alerts/weekly_test.ts
// (یان: deno test)
import { weeklyAlert, weeklyDue } from "./weekly.ts";

const eq = (a: unknown, b: unknown, msg: string) => {
  if (JSON.stringify(a) !== JSON.stringify(b)) throw new Error(`${msg}: ${JSON.stringify(a)} != ${JSON.stringify(b)}`);
};

// هەینی ١١ی کانوونی یەکەمی ٢٠٢٦، کاتژمێر ٧ی ئێوارەی عێراق = ٤ی ئێوارەی UTC
eq(weeklyDue(new Date("2026-12-11T16:00:00Z"), null), "2026-12-11", "friday evening is due");
eq(weeklyDue(new Date("2026-12-11T16:00:00Z"), "2026-12-11"), null, "sent once a day");
eq(weeklyDue(new Date("2026-12-11T14:00:00Z"), null), null, "not before 6pm Iraq");
eq(weeklyDue(new Date("2026-12-10T16:00:00Z"), null), null, "not on Thursday");
eq(weeklyDue(new Date("2026-12-11T22:30:00Z"), null), null, "after midnight Iraq it is Saturday");

const a = weeklyAlert({
  from: "2026-12-05", to: "2026-12-11", present: 900, absent: 100,
  top_absent: [{ name: "ئارام", days: 4 }, { name: "دانا", days: 3 }, { name: "هیوا", days: 2 }, { name: "x", days: 1 }],
  deductions: 25000, deduction_count: 2, overtime_count: 1, leaves: 0, complaints: 3,
});
eq(a.key, "weekly", "key");
eq(a.title, "📊 کورتەی هەفتە (5/12 – 11/12)", "title");
eq(a.body, "ئامادەبوون: 90٪ (900 ئامادە، 100 ئامادەنەبوو)\nزۆرترین ئامادەنەبوون: ئارام (4)، دانا (3)، هیوا (2)\nلێبڕین: 2 (25,000 د.) • ئیزافی: 1 • سکاڵا: 3", "body");
eq(weeklyAlert({ from: "2026-12-05", to: "2026-12-11", present: 0, absent: 0, top_absent: [], deductions: 0,
  deduction_count: 0, overtime_count: 0, leaves: 0, complaints: 0 }).body, "هیچ ئامادەبوونێک تۆمار نەکراوە", "empty week");
console.log("weekly ok");
