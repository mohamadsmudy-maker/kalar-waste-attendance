// node --experimental-strip-types supabase/functions/qr-login/token_test.ts
import assert from "node:assert/strict";
import { parseQr, sha256Hex } from "./token.ts";

const ok = "aB3_-".repeat(6) + "Zz"; // 32
assert.equal(ok.length, 32);
assert.equal(parseQr(`KWA1:${ok}`), ok);
assert.equal(parseQr(`  KWA1:${ok}\n`), ok, "spaces trimmed");
assert.equal(parseQr(`KWA1:${ok}x`), null, "33 chars");
assert.equal(parseQr(`KWA1:${ok.slice(1)}`), null, "31 chars");
assert.equal(parseQr(`KWA1:${ok.slice(1)}+`), null, "not base64url");
assert.equal(parseQr(`https://x/KWA1:${ok}`), null, "must be the whole text");
assert.equal(parseQr(null), null);
assert.equal(await sha256Hex("abc"), "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad");
console.log("qr ok");
