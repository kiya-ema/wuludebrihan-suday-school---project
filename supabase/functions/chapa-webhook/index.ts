// Edge Function: chapa-webhook  (deploy with "Verify JWT" OFF)
// Receives Chapa payment webhooks, checks the HMAC signature, then re-verifies
// the transaction with Chapa's verify API before marking the license paid.
//
// Secrets: CHAPA_SECRET_KEY, CHAPA_WEBHOOK_SECRET
// Webhook URL: https://<project-ref>.supabase.co/functions/v1/chapa-webhook
import { createClient } from "npm:@supabase/supabase-js@2";

async function hmacSha256Hex(secret: string, message: string): Promise<string> {
  const key = await crypto.subtle.importKey(
    "raw",
    new TextEncoder().encode(secret),
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const mac = new Uint8Array(await crypto.subtle.sign("HMAC", key, new TextEncoder().encode(message)));
  return Array.from(mac, (b) => b.toString(16).padStart(2, "0")).join("");
}

function timingSafeEqual(a: string, b: string): boolean {
  if (a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return diff === 0;
}

/**
 * Chapa sends `x-chapa-signature` = HMAC-SHA256(webhook secret, raw body) and
 * `chapa-signature` = HMAC-SHA256(webhook secret, webhook secret). Either valid
 * header is accepted; the transaction is always re-verified with the API anyway.
 */
export async function isValidSignature(req: Request, rawBody: string, secret: string): Promise<boolean> {
  if (!secret) return false;
  const bodySig = req.headers.get("x-chapa-signature");
  if (bodySig && timingSafeEqual(bodySig.toLowerCase(), await hmacSha256Hex(secret, rawBody))) return true;
  const secretSig = req.headers.get("chapa-signature");
  if (secretSig && timingSafeEqual(secretSig.toLowerCase(), await hmacSha256Hex(secret, secret))) return true;
  return false;
}

export async function verifyWithChapa(txRef: string, secretKey: string, fetchImpl: typeof fetch = fetch) {
  const response = await fetchImpl(
    `https://api.chapa.co/v1/transaction/verify/${encodeURIComponent(txRef)}`,
    { headers: { Authorization: `Bearer ${secretKey}` } },
  );
  const body = await response.json().catch(() => null) as
    | { status?: string; data?: Record<string, unknown> | null }
    | null;
  const data = body?.data ?? {};
  const ok = response.ok && body?.status === "success" && data.status === "success" &&
    data.tx_ref === txRef && String(data.currency ?? "").toUpperCase() === "ETB";
  return { ok, amount: Number(data.amount ?? 0), reference: (data.reference as string | undefined) ?? null, raw: body };
}

export interface WebhookDeps {
  webhookSecret: string;
  verify: (txRef: string) => ReturnType<typeof verifyWithChapa>;
  rpc: (fn: string, args: Record<string, unknown>) => Promise<unknown>;
  logEvent: (event: { tx_ref: string | null; source: string; verified: boolean; payload: unknown }) => Promise<void>;
}

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), { status, headers: { "content-type": "application/json" } });
}

export function makeHandler(deps: WebhookDeps) {
  return async (req: Request): Promise<Response> => {
    if (req.method !== "POST") return json({ error: "method_not_allowed" }, 405);
    const rawBody = await req.text();
    if (!(await isValidSignature(req, rawBody, deps.webhookSecret))) {
      return json({ error: "invalid_signature" }, 401);
    }
    let event: Record<string, unknown>;
    try {
      event = JSON.parse(rawBody);
    } catch {
      return json({ error: "invalid_json" }, 400);
    }
    const txRef = typeof event.tx_ref === "string" ? event.tx_ref : null;
    if (!txRef || !txRef.startsWith("wb-")) {
      await deps.logEvent({ tx_ref: txRef, source: "webhook", verified: false, payload: event });
      return json({ status: "ignored" });
    }
    const verification = await deps.verify(txRef);
    await deps.logEvent({ tx_ref: txRef, source: "webhook", verified: verification.ok, payload: event });
    if (!verification.ok) return json({ status: "not_paid" });
    const result = await deps.rpc("mark_license_paid", {
      p_tx_ref: txRef,
      p_amount: verification.amount,
      p_reference: verification.reference,
    }) as { status: string };
    return json({ status: result.status });
  };
}

if (import.meta.main) {
  const supabase = createClient(
    Deno.env.get("SUPABASE_URL")!,
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
    { auth: { persistSession: false } },
  );
  const secretKey = Deno.env.get("CHAPA_SECRET_KEY") ?? "";
  const handler = makeHandler({
    webhookSecret: Deno.env.get("CHAPA_WEBHOOK_SECRET") ?? "",
    verify: (txRef) => verifyWithChapa(txRef, secretKey),
    rpc: async (fn, args) => {
      const { data, error } = await supabase.rpc(fn, args);
      if (error) throw new Error(`${fn}: ${error.message}`);
      return data;
    },
    logEvent: async (event) => {
      const { error } = await supabase.from("payment_events").insert(event);
      if (error) console.error("payment_events insert failed", error.message);
    },
  });
  Deno.serve(async (req) => {
    try {
      return await handler(req);
    } catch (error) {
      console.error(error);
      return json({ error: "server_error" }, 500);
    }
  });
}
