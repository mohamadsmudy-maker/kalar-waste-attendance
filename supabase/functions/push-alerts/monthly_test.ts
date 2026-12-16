// node --experimental-strip-types supabase/functions/push-alerts/monthly_test.ts
// (یان: deno test)
import { monthlyAlert, monthlyDue } from "./monthly.ts";

const eq = (a: unknown, b: unknown, msg: string) => {
  if (JSON.stringify(a) !== JSON.stringify(b)) throw new Error(`${msg}: ${JSON.stringify(a)} != ${JSON.stringify(b)}`);
};

// ١ی کانوونی دووەمی ٢٠٢٧، کاتژمێر ١٠ی بەیانی عێراق = ٧ی بەیانی UTC
eq(monthlyDue(new Date("2027-01-01T07:00:00Z"), null), "2027-01-01", "first of month morning is due");
eq(monthlyDue(new Date("2027-01-01T07:00:00Z"), "2027-01-01"), null, "sent once");
eq(monthlyDue(new Date("2027-01-01T05:00:00Z"), null), null, "not before 9am Iraq");
eq(monthlyDue(new Date("2027-01-02T07:00:00Z"), null), null, "not on the 2nd");
eq(monthlyDue(new Date("2026-12-31T22:30:00Z"), null), null, "1:30am Iraq on the 1st is too early");

const base = {
  from: "2026-12-01", to: "2026-12-31", present: 4500, absent: 500,
  top_absent: [{ name: "ئارام", days: 6 }, { name: "دانا", days: 5 }, { name: "هیوا", days: 4 }, { name: "x", days: 1 }],
  deductions: 150000, deduction_count: 6, overtime_count: 12, leaves: 3, complaints: 0,
  repairs: 4, repair_cost: 1250000, fuel_liters: 8200, fuel_cost: 6560000, store_out: 75, store_in_cost: 2000000,
};
const a = monthlyAlert(base);
eq(a.key, "monthly", "key");
eq(a.title, "📅 کورتەی مانگی 12/2026", "title");
eq(a.body, [
  "ئامادەبوون: 90٪ (4,500 ئامادە، 500 ئامادەنەبوو)",
  "زۆرترین ئامادەنەبوون: ئارام (6)، دانا (5)، هیوا (4)",
  "لێبڕین: 6 (150,000 د.) • ئیزافی: 12 • مۆڵەت: 3",
  "چاککردنەوە: 4 (1,250,000 د.) • سووتەمەنی: 8,200 لیتر (6,560,000 د.) • دانی مەخزەن: 75 • کڕینی مەخزەن: 2,000,000 د.",
].join("\n"), "body");
eq(monthlyAlert({ ...base, present: 0, absent: 0, top_absent: [], deduction_count: 0, overtime_count: 0, leaves: 0,
  repairs: 0, fuel_liters: 0, store_out: 0, store_in_cost: 0 }).body, "هیچ ئامادەبوونێک تۆمار نەکراوە", "empty month");
console.log("monthly ok");
