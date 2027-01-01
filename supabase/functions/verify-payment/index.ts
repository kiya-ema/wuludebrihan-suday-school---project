// Edge Function: verify-payment
// Called by the app after Chapa checkout returns. Re-verifies the transaction
// directly with Chapa (secret key stays on the server) and marks the license
// paid. The chapa-webhook function does the same thing asynchronously; both
// paths are idempotent.
//
// POST { tx_ref: string } -> { status: "paid" | "already_paid" | "not_paid" | ... }
//
// Secrets: CHAPA_SECRET_KEY
import { createClient } from "npm:@supabase/supabase-js@2";

export interface ChapaVerification {
  ok: boolean;
  amount: number;
  reference: string | null;
  raw: unknown;
}

export async function verifyWithChapa(
  txRef: string,
  secretKey: string,
  fetchImpl: typeof fetch = fetch,
): Promise<ChapaVerification> {
  const response = await fetchImpl(
    `https://api.chapa.co/v1/transaction/verify/${encodeURIComponent(txRef)}`,
    { headers: { Authorization: `Bearer ${secretKey}` } },
  );
  const body = await response.json().catch(() => null) as
    | { status?: string; data?: Record<string, unknown> | null }
    | null;
  const data = body?.data ?? {};
  const ok = response.ok &&
    body?.status === "success" &&
    data.status === "success" &&
    data.tx_ref === txRef &&
    String(data.currency ?? "").toUpperCase() === "ETB";
  return {
    ok,
    amount: Number(data.amount ?? 0),
    reference: (data.reference as string | undefined) ?? null,
    raw: body,
  };
}

export interface VerifyDeps {
  verify: (txRef: string) => Promise<ChapaVerification>;
  rpc: (fn: string, args: Record<string, unknown>) => Promise<unknown>;
  logEvent: (event: { tx_ref: string; source: string; verified: boolean; payload: unknown }) => Promise<void>;
}

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "content-type": "application/json; charset=utf-8" },
  });
}

export async function confirmPayment(deps: VerifyDeps, txRef: string, source: string) {
  const verification = await deps.verify(txRef);
  await deps.logEvent({ tx_ref: txRef, source, verified: verification.ok, payload: verification.raw });
  if (!verification.ok) return { status: "not_paid" };
  return await deps.rpc("mark_license_paid", {
    p_tx_ref: txRef,
    p_amount: verification.amount,
    p_reference: verification.reference,
  }) as { status: string; activation_code?: string };
}

export function makeHandler(deps: VerifyDeps) {
  return async (req: Request): Promise<Response> => {
    if (req.method !== "POST") return json({ error: "method_not_allowed" }, 405);
    let input: { tx_ref?: unknown };
    try {
      input = await req.json();
    } catch {
      return json({ error: "invalid_json" }, 400);
    }
    const txRef = typeof input.tx_ref === "string" ? input.tx_ref.trim() : "";
    if (!/^wb-[0-9a-f]{24}$/.test(txRef)) return json({ error: "invalid_tx_ref" }, 400);
    const result = await confirmPayment(deps, txRef, "client_verify");
    // Never reveal the activation code here: the app already received it from create-order.
    return json({ status: result.status });
  };
}

if (import.meta.main) {
  const supabase = createClient(
    Deno.env.get("SUPABASE_URL")!,
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
    { auth: { persistSession: false } },
  );
  const secret = Deno.env.get("CHAPA_SECRET_KEY") ?? "";
  const handler = makeHandler({
    verify: (txRef) => verifyWithChapa(txRef, secret),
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
