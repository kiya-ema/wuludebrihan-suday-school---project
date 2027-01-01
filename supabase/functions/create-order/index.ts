// Edge Function: create-order
// Creates a pending license with a server-generated Chapa tx_ref and
// activation code before the app opens Chapa checkout.
//
// POST { phone: string, device_id: string }
//   -> { tx_ref, activation_code, amount, currency }
import { createClient } from "npm:@supabase/supabase-js@2";

export interface OrderDeps {
  rpc: (fn: string, args: Record<string, unknown>) => Promise<{ data: unknown; error: { message: string; code?: string } | null }>;
}

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "content-type": "application/json; charset=utf-8" },
  });
}

export function normalizePhone(raw: string): string {
  const digits = raw.replace(/[\s\-()]/g, "");
  if (/^\+2519\d{8}$|^\+2517\d{8}$/.test(digits)) return digits;
  if (/^2519\d{8}$|^2517\d{8}$/.test(digits)) return `+${digits}`;
  if (/^0[79]\d{8}$/.test(digits)) return digits;
  if (/^[79]\d{8}$/.test(digits)) return `0${digits}`;
  return "";
}

export function makeHandler(deps: OrderDeps) {
  return async (req: Request): Promise<Response> => {
    if (req.method !== "POST") return json({ error: "method_not_allowed" }, 405);
    let input: { phone?: unknown; device_id?: unknown };
    try {
      input = await req.json();
    } catch {
      return json({ error: "invalid_json" }, 400);
    }
    const phone = typeof input.phone === "string" ? normalizePhone(input.phone) : "";
    const deviceId = typeof input.device_id === "string" ? input.device_id : "";
    if (!phone) return json({ error: "invalid_phone" }, 400);
    if (deviceId.length < 16 || deviceId.length > 128) return json({ error: "invalid_device" }, 400);

    const { data, error } = await deps.rpc("create_license_order", {
      p_phone: phone,
      p_device_id: deviceId,
    });
    if (error) {
      if (error.code === "54000") return json({ error: "too_many_pending_orders" }, 429);
      if (error.code === "22023") return json({ error: "invalid_input" }, 400);
      throw new Error(error.message);
    }
    return json(data);
  };
}

if (import.meta.main) {
  const supabase = createClient(
    Deno.env.get("SUPABASE_URL")!,
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
    { auth: { persistSession: false } },
  );
  const handler = makeHandler({
    rpc: async (fn, args) => {
      const { data, error } = await supabase.rpc(fn, args);
      return { data, error };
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
