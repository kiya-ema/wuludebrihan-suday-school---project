// Edge Function: activate
// Binds a paid license to one device (via the atomic `activate_license` RPC)
// and returns a server-signed, device-bound receipt for offline use.
//
// POST { code: string, device_id: string }          -> first activation / re-activation
// POST { license_id: string, device_id: string }    -> periodic online re-verification
//
// Secrets: LICENSE_SIGNING_KEY (base64 PKCS#8 Ed25519 private key),
//          OFFLINE_GRACE_DAYS (optional, default 7).
// Self-contained single file so it can be pasted into the Supabase dashboard editor.
import { createClient } from "npm:@supabase/supabase-js@2";

export type ActivationStatus =
  | "invalid_code"
  | "invalid_device"
  | "unpaid"
  | "bound"
  | "already_bound"
  | "device_mismatch"
  | "revoked"
  | "rate_limited";

export interface ReceiptPayload {
  v: 1;
  lid: string;
  did: string;
  st: "paid";
  iat: number;
  exp: number;
}

export function base64UrlEncode(bytes: Uint8Array): string {
  let binary = "";
  for (const b of bytes) binary += String.fromCharCode(b);
  return btoa(binary).replaceAll("+", "-").replaceAll("/", "_").replace(/=+$/, "");
}

export function base64Decode(value: string): Uint8Array<ArrayBuffer> {
  const normalized = value.trim().replaceAll("-", "+").replaceAll("_", "/");
  const padded = normalized + "=".repeat((4 - (normalized.length % 4)) % 4);
  const binary = atob(padded);
  const out = new Uint8Array(new ArrayBuffer(binary.length));
  for (let i = 0; i < binary.length; i++) out[i] = binary.charCodeAt(i);
  return out;
}

export async function importSigningKey(pkcs8Base64: string): Promise<CryptoKey> {
  return await crypto.subtle.importKey(
    "pkcs8",
    base64Decode(pkcs8Base64),
    { name: "Ed25519" },
    false,
    ["sign"],
  );
}

/** Token format: base64url(JSON payload) + "." + base64url(Ed25519 signature over the first part). */
export async function signReceipt(key: CryptoKey, payload: ReceiptPayload): Promise<string> {
  const body = base64UrlEncode(new TextEncoder().encode(JSON.stringify(payload)));
  const signature = new Uint8Array(
    await crypto.subtle.sign({ name: "Ed25519" }, key, new TextEncoder().encode(body)),
  );
  return `${body}.${base64UrlEncode(signature)}`;
}

export function buildPayload(
  licenseId: string,
  deviceId: string,
  graceDays: number,
  nowMs = Date.now(),
): ReceiptPayload {
  const iat = Math.floor(nowMs / 1000);
  return { v: 1, lid: licenseId, did: deviceId, st: "paid", iat, exp: iat + graceDays * 86400 };
}

export interface ActivateDeps {
  rpc: (fn: string, args: Record<string, unknown>) => Promise<unknown>;
  signingKey: () => Promise<CryptoKey>;
  graceDays: number;
  now?: () => number;
}

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "content-type": "application/json; charset=utf-8" },
  });
}

export function clientIp(req: Request): string | null {
  const forwarded = req.headers.get("x-forwarded-for");
  return forwarded ? forwarded.split(",")[0].trim() : null;
}

export function makeHandler(deps: ActivateDeps) {
  return async (req: Request): Promise<Response> => {
    if (req.method !== "POST") return json({ error: "method_not_allowed" }, 405);
    let input: { code?: unknown; device_id?: unknown; license_id?: unknown };
    try {
      input = await req.json();
    } catch {
      return json({ error: "invalid_json" }, 400);
    }
    const deviceId = typeof input.device_id === "string" ? input.device_id : "";
    if (deviceId.length < 16 || deviceId.length > 128) {
      return json({ status: "invalid_device" }, 400);
    }

    let status: ActivationStatus;
    let licenseId: string | undefined;
    if (typeof input.license_id === "string" && !input.code) {
      status = (await deps.rpc("license_status", {
        p_license_id: input.license_id,
        p_device_id: deviceId,
      })) as ActivationStatus;
      licenseId = input.license_id;
    } else if (typeof input.code === "string" && input.code.trim().length > 0) {
      const result = (await deps.rpc("activate_license", {
        p_code: input.code,
        p_device_id: deviceId,
        p_client_ip: clientIp(req),
      })) as { status: ActivationStatus; license_id?: string };
      status = result.status;
      licenseId = result.license_id;
    } else {
      return json({ error: "code_or_license_id_required" }, 400);
    }

    if ((status === "bound" || status === "already_bound") && licenseId) {
      const payload = buildPayload(licenseId, deviceId, deps.graceDays, deps.now?.());
      const receipt = await signReceipt(await deps.signingKey(), payload);
      return json({ status, license_id: licenseId, receipt, expires_at: payload.exp });
    }
    const httpStatus = status === "rate_limited" ? 429 : 200;
    return json({ status }, httpStatus);
  };
}

if (import.meta.main) {
  const supabase = createClient(
    Deno.env.get("SUPABASE_URL")!,
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
    { auth: { persistSession: false } },
  );
  let cachedKey: Promise<CryptoKey> | undefined;
  const handler = makeHandler({
    rpc: async (fn, args) => {
      const { data, error } = await supabase.rpc(fn, args);
      if (error) throw new Error(`${fn}: ${error.message}`);
      return data;
    },
    signingKey: () => (cachedKey ??= importSigningKey(Deno.env.get("LICENSE_SIGNING_KEY") ?? "")),
    graceDays: Number(Deno.env.get("OFFLINE_GRACE_DAYS") ?? "7"),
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
