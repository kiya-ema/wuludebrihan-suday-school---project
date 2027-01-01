// Regenerates test/fixtures/license_receipt_fixture.json (TEST-ONLY key pair)
// so the Dart verifier is tested against receipts produced by the real signer.
// deno run --allow-write supabase/functions/tests/make_receipt_fixture.ts
import { base64UrlEncode, buildPayload, signReceipt } from "../activate/index.ts";

const pair = await crypto.subtle.generateKey({ name: "Ed25519" }, true, ["sign", "verify"]) as CryptoKeyPair;
const publicRaw = new Uint8Array(await crypto.subtle.exportKey("raw", pair.publicKey));
const deviceId = "dev-fixture-0000000000000000000000";
const payload = buildPayload("00000000-0000-4000-8000-000000000001", deviceId, 7, Date.UTC(2027, 0, 1) );
const receipt = await signReceipt(pair.privateKey, payload);
const fixture = {
  comment: "TEST-ONLY key pair. Never use in production.",
  public_key: btoa(String.fromCharCode(...publicRaw)),
  device_id: deviceId,
  receipt,
  payload,
  public_key_url_safe_example: base64UrlEncode(publicRaw),
};
await Deno.writeTextFile(
  new URL("../../../test/fixtures/license_receipt_fixture.json", import.meta.url),
  JSON.stringify(fixture, null, 2) + "\n",
);
console.log("fixture written");
