import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const allowedOrigin = Deno.env.get("ALLOWED_ORIGIN") ?? "";
const cors = (origin: string) => ({
  "Access-Control-Allow-Origin": origin === allowedOrigin && allowedOrigin ? origin : "null",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Vary": "Origin",
  "Content-Type": "application/json",
});
const reply = (req: Request, status: number, body: Record<string, unknown>) =>
  new Response(JSON.stringify(body), { status, headers: cors(req.headers.get("Origin") ?? "") });

Deno.serve(async (req: Request) => {
  const origin = req.headers.get("Origin") ?? "";
  if (!allowedOrigin) return reply(req, 503, { error: "ALLOWED_ORIGIN has not been configured." });
  if (origin !== allowedOrigin) return reply(req, 403, { error: "Origin is not authorised." });
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors(origin) });
  if (req.method !== "POST") return reply(req, 405, { error: "Method not allowed." });

  const url = Deno.env.get("SUPABASE_URL") ?? "";
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY") ?? "";
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
  if (!url || !anonKey || !serviceKey) return reply(req, 503, { error: "Supabase function secrets are incomplete." });

  const token = (req.headers.get("Authorization") ?? "").replace(/^Bearer\s+/i, "");
  if (!token) return reply(req, 401, { error: "A signed-in Registry session is required." });

  const caller = createClient(url, anonKey, { auth: { persistSession: false, autoRefreshToken: false } });
  const { data: authData, error: authError } = await caller.auth.getUser(token);
  if (authError || !authData.user) return reply(req, 401, { error: "The supplied session is invalid or expired." });

  const admin = createClient(url, serviceKey, { auth: { persistSession: false, autoRefreshToken: false } });
  const { data: actor, error: actorError } = await admin.from("profiles")
    .select("role,is_active").eq("id", authData.user.id).maybeSingle();
  if (actorError || !actor || !["registrar","super_admin"].includes(actor.role) || actor.is_active !== true) {
    return reply(req, 403, { error: "Only an active Registrar or Super Administrator can matriculate an applicant." });
  }

  let body: {
    applicant_id?: string;
    application_id?: string;
    matric_number?: string;
    entry_session?: string;
    current_level?: string;
  };
  try { body = await req.json(); }
  catch { return reply(req, 400, { error: "Request body must be valid JSON." }); }

  const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;
  if (!uuid.test(body.applicant_id ?? "") || !uuid.test(body.application_id ?? "")) {
    return reply(req, 400, { error: "Valid applicant_id and application_id UUIDs are required." });
  }
  if (!body.matric_number?.trim() || !body.entry_session?.trim() || !body.current_level?.trim()) {
    return reply(req, 400, { error: "Matriculation number, entry session and current level are required." });
  }

  const { data, error } = await admin.rpc("matriculate_applicant", {
    p_actor_id: authData.user.id,
    p_applicant_id: body.applicant_id,
    p_application_id: body.application_id,
    p_matric_number: body.matric_number.trim(),
    p_entry_session: body.entry_session.trim(),
    p_current_level: body.current_level.trim(),
  });
  if (error) return reply(req, 400, { error: "Matriculation was rejected.", detail: error.message });
  return reply(req, 200, { success: true, result: data, message: "Applicant converted to an active student record. Audit event recorded." });
});
