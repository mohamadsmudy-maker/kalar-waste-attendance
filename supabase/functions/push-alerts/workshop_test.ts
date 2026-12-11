// node --experimental-strip-types supabase/functions/push-alerts/workshop_test.ts
import { workshopAlerts } from "./workshop.ts";

const eq = (a: unknown, b: unknown, msg: string) => {
  if (JSON.stringify(a) !== JSON.stringify(b)) throw new Error(`${msg}: ${JSON.stringify(a)} != ${JSON.stringify(b)}`);
};
const none = { staff: [], admin: [], store: [] };

eq(workshopAlerts(null, { open: 3, oil: ["225"] }), none, "first run only remembers");
const a = workshopAlerts({ open: 1, oil: [] }, { open: 2, oil: ["225"] });
eq(a.staff.map((x) => x.key), ["ws_open", "ws_oil"], "staff: new problem and oil");
eq(a.admin.map((x) => x.key), ["ws_oil"], "admin: oil only");
eq(a.admin[0].body, "225: کەمتر لە ٥٠٠ کم ماوە", "oil text");
eq(workshopAlerts({ open: 2, oil: ["225"] }, { open: 1, oil: ["225"] }), none, "nothing new");

// کۆنە state بێ low/fuel/repeat ← یەکەم جار تەنها لەبیر دەکرێت
eq(workshopAlerts({ open: 0, oil: [] }, { open: 0, oil: [], low: ["گسک"], fuel: ["9|225|twice|30"], repeat: ["4|225|دینەمۆ|10"] }),
  none, "new fields are only remembered the first time");
const b = workshopAlerts(
  { open: 0, oil: [], low: [], fuel: [], repeat: [] },
  { open: 0, oil: [], low: ["گسک"], fuel: ["9|225 (12345)|twice|30.0"], repeat: ["4|225|دینەمۆ|10"] },
);
eq(b.staff.map((x) => x.key), ["ws_rep_4"], "workshop: repeat repair");
eq(b.store.map((x) => x.key), ["st_low"], "keeper: low stock");
eq(b.admin.map((x) => x.key), ["ws_rep_4", "st_low", "fuel_9"], "admin: everything");
eq(b.admin[2].body, "225 (12345): 30 لیتر • دوو جار لە یەک ڕۆژدا", "fuel text");
eq(b.admin[0].body, "225: دینەمۆ • 10 ڕۆژ دوای جاری پێشوو", "repeat text");
console.log("workshop alerts ok");
