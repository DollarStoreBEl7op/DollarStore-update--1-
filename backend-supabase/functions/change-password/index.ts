// Edge Function: change-password
// Accepts { currentPassword, password } from a signed-in user. Verifies the CURRENT password
// before changing it. Frontend maps HTTP 401 -> "invalid credentials".
import { createClient } from "npm:@supabase/supabase-js@2";

const URL_ = Deno.env.get("SUPABASE_URL")!;
const ANON = Deno.env.get("SUPABASE_ANON_KEY")!;
const SERVICE = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const cors = {
  "Access-Control-Allow-Origin": Deno.env.get("ALLOWED_ORIGIN") ?? "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const json = (b: unknown, status = 200) =>
  new Response(JSON.stringify(b), { status, headers: { ...cors, "Content-Type": "application/json" } });
const opts = { auth: { persistSession: false, autoRefreshToken: false } };

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ error: "method_not_allowed" }, 405);

  const token = (req.headers.get("Authorization") ?? "").replace(/^Bearer\s+/i, "");
  if (!token) return json({ error: "auth_required" }, 401);

  let body: any;
  try { body = await req.json(); } catch { return json({ error: "bad_request" }, 400); }
  const current = String(body?.currentPassword ?? "");
  const next = String(body?.password ?? "");
  if (!current) return json({ error: "invalid_credentials" }, 401);
  if (next.length < 8 || next.length > 128) return json({ error: "weak_password" }, 400);
  if (next === current) return json({ error: "same_password" }, 400);

  try {
    const admin = createClient(URL_, SERVICE, opts);
    const { data: u, error: uErr } = await admin.auth.getUser(token);
    if (uErr || !u.user?.email) return json({ error: "auth_required" }, 401);

    const key = `pwchange|${u.user.id}`;
    const { data: allowed } = await admin.rpc("ds_check_login_rate", { p_key: key, p_max: 5, p_window_seconds: 900 });
    if (allowed === false) return json({ error: "rate_limited" }, 429);

    const verify = await createClient(URL_, ANON, opts).auth.signInWithPassword({
      email: u.user.email, password: current,
    });
    if (verify.error) {
      await admin.rpc("ds_record_login_failure", { p_key: key });
      return json({ error: "invalid_credentials" }, 401);
    }

    const { error } = await admin.auth.admin.updateUserById(u.user.id, { password: next });
    if (error) return json({ error: "weak_password" }, 400);
    await admin.rpc("ds_clear_login_attempts", { p_key: key });
    return json({ ok: true });
  } catch (e) {
    console.error("change-password", e);
    return json({ error: "service_unavailable" }, 500);
  }
});
