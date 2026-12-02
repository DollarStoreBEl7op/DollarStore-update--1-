// Edge Function: username-login
// Accepts { identifier: email-or-username, password } and returns { access_token, refresh_token }.
// Contract matches the frontend (AuthContext.signIn):
//   401 invalid_credentials · 429 rate_limited · 200 {error:"account_suspended"} · 5xx service_unavailable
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

  let body: any;
  try { body = await req.json(); } catch { return json({ error: "invalid_credentials" }, 400); }
  const identifier = String(body?.identifier ?? "").trim().toLowerCase();
  const password = String(body?.password ?? "");
  if (!identifier || !password || identifier.length > 254 || password.length > 128)
    return json({ error: "invalid_credentials" }, 400);

  try {
    const admin = createClient(URL_, SERVICE, opts);
    const ip = req.headers.get("x-forwarded-for")?.split(",")[0].trim() ?? "unknown";
    const key = `login|${ip}|${identifier}`;

    const { data: allowed } = await admin.rpc("ds_check_login_rate", { p_key: key, p_max: 8, p_window_seconds: 900 });
    if (allowed === false) return json({ error: "rate_limited" }, 429);

    // Resolve username -> email (same generic failure whether the user exists or not)
    let email = identifier;
    if (!identifier.includes("@")) {
      const handle = identifier.replace(/^@/, "");
      const { data: prof } = await admin.from("profiles").select("id").eq("username", handle).maybeSingle();
      const found = prof?.id ? await admin.auth.admin.getUserById(prof.id) : null;
      email = found?.data?.user?.email ?? "";
    }
    const fail = async () => {
      await admin.rpc("ds_record_login_failure", { p_key: key });
      return json({ error: "invalid_credentials" }, 401);
    };
    if (!email) return await fail();

    const anon = createClient(URL_, ANON, opts);
    const { data, error } = await anon.auth.signInWithPassword({ email, password });
    if (error || !data.session) return await fail();

    const { data: prof } = await admin.from("profiles").select("status").eq("id", data.user.id).maybeSingle();
    if (prof?.status && prof.status !== "active") return json({ error: "account_suspended" }, 200);

    await admin.rpc("ds_clear_login_attempts", { p_key: key });
    return json({
      access_token: data.session.access_token,
      refresh_token: data.session.refresh_token,
      expires_in: data.session.expires_in,
    });
  } catch (e) {
    console.error("username-login", e);
    return json({ error: "service_unavailable" }, 500);
  }
});
