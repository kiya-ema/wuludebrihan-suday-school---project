import { assert, assertEquals } from "jsr:@std/assert@1";
import * as activate from "../activate/index.ts";
import * as createOrder from "../create-order/index.ts";
import * as verifyPayment from "../verify-payment/index.ts";
import * as webhook from "../chapa-webhook/index.ts";

const DEVICE = "dev-0123456789abcdef0123456789abcdef";

async function newKeyPair() {
  const pair = await crypto.subtle.generateKey({ name: "Ed25519" }, true, ["sign", "verify"]) as CryptoKeyPair;
  const pkcs8 = new Uint8Array(await crypto.subtle.exportKey("pkcs8", pair.privateKey));
  return { pair, pkcs8Base64: btoa(String.fromCharCode(...pkcs8)) };
}

function post(body: unknown, headers: Record<string, string> = {}) {
  return new Request("http://localhost/fn", {
    method: "POST",
    body: typeof body === "string" ? body : JSON.stringify(body),
    headers: { "content-type": "application/json", ...headers },
  });
}

Deno.test("activate: signs a device-bound receipt that verifies with the public key", async () => {
  const { pair, pkcs8Base64 } = await newKeyPair();
  const calls: unknown[] = [];
  const handler = activate.makeHandler({
    rpc: (fn, args) => {
      calls.push([fn, args]);
      return Promise.resolve({ status: "bound", license_id: "lic-1" });
    },
    signingKey: () => activate.importSigningKey(pkcs8Base64),
    graceDays: 7,
    now: () => 1_800_000_000_000,
  });
  const res = await handler(post({ code: "WB-AAAA-BBBB", device_id: DEVICE }, { "x-forwarded-for": "1.2.3.4, 5.6.7.8" }));
  assertEquals(res.status, 200);
  const body = await res.json();
  assertEquals(body.status, "bound");
  assertEquals(calls, [["activate_license", { p_code: "WB-AAAA-BBBB", p_device_id: DEVICE, p_client_ip: "1.2.3.4" }]]);

  const [payloadPart, sigPart] = body.receipt.split(".");
  const ok = await crypto.subtle.verify(
    { name: "Ed25519" },
    pair.publicKey,
    activate.base64Decode(sigPart),
    new TextEncoder().encode(payloadPart),
  );
  assert(ok);
  const payload = JSON.parse(new TextDecoder().decode(activate.base64Decode(payloadPart)));
  assertEquals(payload, { v: 1, lid: "lic-1", did: DEVICE, st: "paid", iat: 1_800_000_000, exp: 1_800_000_000 + 7 * 86400 });
});

Deno.test("activate: mismatch returns no receipt", async () => {
  const handler = activate.makeHandler({
    rpc: () => Promise.resolve({ status: "device_mismatch" }),
    signingKey: () => Promise.reject(new Error("must not sign")),
    graceDays: 7,
  });
  const body = await (await handler(post({ code: "WB-AAAA-BBBB", device_id: DEVICE }))).json();
  assertEquals(body, { status: "device_mismatch" });
});

Deno.test("activate: re-verification by license id", async () => {
  const { pkcs8Base64 } = await newKeyPair();
  const handler = activate.makeHandler({
    rpc: (fn) => Promise.resolve(fn === "license_status" ? "revoked" : null),
    signingKey: () => activate.importSigningKey(pkcs8Base64),
    graceDays: 7,
  });
  const body = await (await handler(post({ license_id: "lic-1", device_id: DEVICE }))).json();
  assertEquals(body, { status: "revoked" });
});

Deno.test("activate: rejects bad device ids and rate limits", async () => {
  const handler = activate.makeHandler({
    rpc: () => Promise.resolve({ status: "rate_limited" }),
    signingKey: () => Promise.reject(new Error("unused")),
    graceDays: 7,
  });
  assertEquals((await handler(post({ code: "x", device_id: "short" }))).status, 400);
  assertEquals((await handler(post({ code: "x", device_id: DEVICE }))).status, 429);
});

Deno.test("create-order: normalizes Ethiopian phone numbers", () => {
  assertEquals(createOrder.normalizePhone("0911 22 33 44"), "0911223344");
  assertEquals(createOrder.normalizePhone("911223344"), "0911223344");
  assertEquals(createOrder.normalizePhone("251711223344"), "+251711223344");
  assertEquals(createOrder.normalizePhone("+251911223344"), "+251911223344");
  assertEquals(createOrder.normalizePhone("12345"), "");
});

Deno.test("create-order: maps rate limit errors", async () => {
  const handler = createOrder.makeHandler({
    rpc: () => Promise.resolve({ data: null, error: { message: "too many", code: "54000" } }),
  });
  assertEquals((await handler(post({ phone: "0911223344", device_id: DEVICE }))).status, 429);
});

function chapaFetch(data: Record<string, unknown>, status = "success"): typeof fetch {
  return () => Promise.resolve(new Response(JSON.stringify({ status, data }), { status: 200 }));
}

Deno.test("verify-payment: requires success + matching tx_ref + ETB", async () => {
  const tx = "wb-0123456789abcdef01234567";
  assert((await verifyPayment.verifyWithChapa(tx, "k", chapaFetch({ status: "success", tx_ref: tx, currency: "ETB", amount: "150" }))).ok);
  assert(!(await verifyPayment.verifyWithChapa(tx, "k", chapaFetch({ status: "pending", tx_ref: tx, currency: "ETB" }))).ok);
  assert(!(await verifyPayment.verifyWithChapa(tx, "k", chapaFetch({ status: "success", tx_ref: "other", currency: "ETB" }))).ok);
  assert(!(await verifyPayment.verifyWithChapa(tx, "k", chapaFetch({ status: "success", tx_ref: tx, currency: "USD" }))).ok);
});

Deno.test("verify-payment: marks paid only after verification", async () => {
  const tx = "wb-0123456789abcdef01234567";
  const rpcCalls: unknown[] = [];
  const handler = verifyPayment.makeHandler({
    verify: () => Promise.resolve({ ok: true, amount: 150, reference: "APx", raw: {} }),
    rpc: (fn, args) => {
      rpcCalls.push([fn, args]);
      return Promise.resolve({ status: "paid", activation_code: "WB-SECRET" });
    },
    logEvent: () => Promise.resolve(),
  });
  const body = await (await handler(post({ tx_ref: tx }))).json();
  assertEquals(body, { status: "paid" });
  assertEquals(rpcCalls, [["mark_license_paid", { p_tx_ref: tx, p_amount: 150, p_reference: "APx" }]]);
  assertEquals((await handler(post({ tx_ref: "../etc" }))).status, 400);
});

async function hmac(secret: string, message: string) {
  const key = await crypto.subtle.importKey("raw", new TextEncoder().encode(secret), { name: "HMAC", hash: "SHA-256" }, false, ["sign"]);
  const mac = new Uint8Array(await crypto.subtle.sign("HMAC", key, new TextEncoder().encode(message)));
  return Array.from(mac, (b) => b.toString(16).padStart(2, "0")).join("");
}

Deno.test("chapa-webhook: rejects bad signatures and verifies before marking paid", async () => {
  const tx = "wb-0123456789abcdef01234567";
  let marked = 0;
  const handler = webhook.makeHandler({
    webhookSecret: "whsec",
    verify: () => Promise.resolve({ ok: true, amount: 150, reference: "ref", raw: {} }),
    rpc: () => {
      marked++;
      return Promise.resolve({ status: "paid" });
    },
    logEvent: () => Promise.resolve(),
  });
  const raw = JSON.stringify({ tx_ref: tx, status: "success" });
  assertEquals((await handler(post(raw, { "x-chapa-signature": "deadbeef" }))).status, 401);
  assertEquals(marked, 0);

  const ok = await handler(post(raw, { "x-chapa-signature": await hmac("whsec", raw) }));
  assertEquals(await ok.json(), { status: "paid" });
  const ok2 = await handler(post(raw, { "chapa-signature": await hmac("whsec", "whsec") }));
  assertEquals(ok2.status, 200);
  assertEquals(marked, 2);
});

Deno.test("chapa-webhook: unverified transaction is not marked paid", async () => {
  let marked = 0;
  const handler = webhook.makeHandler({
    webhookSecret: "whsec",
    verify: () => Promise.resolve({ ok: false, amount: 0, reference: null, raw: {} }),
    rpc: () => {
      marked++;
      return Promise.resolve({});
    },
    logEvent: () => Promise.resolve(),
  });
  const raw = JSON.stringify({ tx_ref: "wb-0123456789abcdef01234567" });
  const res = await handler(post(raw, { "x-chapa-signature": await hmac("whsec", raw) }));
  assertEquals(await res.json(), { status: "not_paid" });
  assertEquals(marked, 0);
});

Deno.test("cross-language fixture used by the Dart receipt test still verifies", async () => {
  const fixture = JSON.parse(await Deno.readTextFile(new URL("../../../test/fixtures/license_receipt_fixture.json", import.meta.url)));
  const publicKey = await crypto.subtle.importKey("raw", activate.base64Decode(fixture.public_key), { name: "Ed25519" }, false, ["verify"]);
  const [payloadPart, sigPart] = fixture.receipt.split(".");
  assert(await crypto.subtle.verify({ name: "Ed25519" }, publicKey, activate.base64Decode(sigPart), new TextEncoder().encode(payloadPart)));
});
