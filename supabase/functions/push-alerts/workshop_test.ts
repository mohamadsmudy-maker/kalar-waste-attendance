// node --experimental-strip-types supabase/functions/push-alerts/workshop_test.ts
import { workshopAlerts } from "./workshop.ts";

const eq = (a: unknown, b: unknown, msg: string) => {
  if (JSON.stringify(a) !== JSON.stringify(b)) throw new Error(`${msg}: ${JSON.stringify(a)} != ${JSON.stringify(b)}`);
};

eq(workshopAlerts(null, { open: 3, oil: ["225"] }), { staff: [], admin: [] }, "first run only remembers");
const a = workshopAlerts({ open: 1, oil: [] }, { open: 2, oil: ["225"] });
eq(a.staff.map((x) => x.key), ["ws_open", "ws_oil"], "staff: new problem and oil");
eq(a.admin.map((x) => x.key), ["ws_oil"], "admin: oil only");
eq(a.admin[0].body, "225: کەمتر لە ٥٠٠ کم ماوە", "oil text");
eq(workshopAlerts({ open: 2, oil: ["225"] }, { open: 1, oil: ["225"] }), { staff: [], admin: [] }, "nothing new");
console.log("workshop alerts ok");
