import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const allowedOrigin = Deno.env.get("ALLOWED_ORIGIN") ?? "";
const headersFor = (origin: string) => ({
  "Access-Control-Allow-Origin": origin === allowedOrigin && allowedOrigin ? origin : "null",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Vary": "Origin",
  "Content-Type": "application/json",
});

const reply = (req: Request, status: number, payload: Record<string, unknown>) =>
  new Response(JSON.stringify(payload), { status, headers: headersFor(req.headers.get("Origin") ?? "") });

Deno.serve(async (req: Request) => {
  const origin = req.headers.get("Origin") ?? "";
  if (!allowedOrigin) return reply(req, 503, { error: "ALLOWED_ORIGIN has not been configured." });
  if (origin !== allowedOrigin) return reply(req, 403, { error: "Origin is not authorised." });
  if (req.method === "OPTIONS") return new Response("ok", { headers: headersFor(origin) });
  if (req.method !== "POST") return reply(req, 405, { error: "Method not allowed." });

  const supabaseUrl = Deno.env.get("SUPABASE_URL") ?? "";
  const anonKey = Deno.env.get("SUPABASE_ANON_KEY") ?? "";
  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
  if (!supabaseUrl || !anonKey || !serviceRoleKey) {
    return reply(req, 503, { error: "The institutional Supabase function secrets are incomplete." });
  }

  const authorization = req.headers.get("Authorization") ?? "";
  const token = authorization.replace(/^Bearer\s+/i, "");
  if (!token) return reply(req, 401, { error: "A valid signed-in staff session is required." });

  const callerClient = createClient(supabaseUrl, anonKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const { data: callerData, error: callerError } = await callerClient.auth.getUser(token);
  if (callerError || !callerData.user) return reply(req, 401, { error: "The supplied session is invalid or expired." });

  const admin = createClient(supabaseUrl, serviceRoleKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });
  const { data: actor, error: actorError } = await admin
    .from("profiles").select("role,is_active").eq("id", callerData.user.id).maybeSingle();
  if (actorError || !actor || actor.role !== "super_admin" || actor.is_active !== true) {
    return reply(req, 403, { error: "Only an active Super Administrator can provision staff roles." });
  }

  let body: { user_id?: string; role?: string };
  try {
    body = await req.json();
  } catch {
    return reply(req, 400, { error: "Request body must be valid JSON." });
  }
  const userId = (body.user_id ?? "").trim();
  const role = (body.role ?? "").trim();
  const uuidPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;
  const allowedRoles = ["lecturer", "admissions_officer", "registrar", "bursar", "ict_admin"];
  if (!uuidPattern.test(userId)) return reply(req, 400, { error: "A valid existing Auth user_id is required." });
  if (!allowedRoles.includes(role)) return reply(req, 400, { error: "Role is not permitted through staff provisioning." });
  if (userId === callerData.user.id) return reply(req, 400, { error: "A Super Administrator cannot change their own role through this endpoint." });

  const { data: targetData, error: targetError } = await admin.auth.admin.getUserById(userId);
  if (targetError || !targetData.user) return reply(req, 404, { error: "The target Auth account was not found." });
  if (!targetData.user.email_confirmed_at) {
    return reply(req, 409, { error: "The target account email must be verified before staff provisioning." });
  }

  const { error: profileError } = await admin.from("profiles").upsert({
    id: userId,
    email: targetData.user.email ?? null,
    full_name: String(targetData.user.user_metadata?.full_name ?? ""),
    role,
    is_active: true,
  }, { onConflict: "id" });
  if (profileError) return reply(req, 500, { error: "Staff profile provisioning failed.", detail: profileError.message });

  const { error: auditError } = await admin.from("audit_logs").insert({
    actor_id: callerData.user.id,
    action: "PROVISION_STAFF_ROLE",
    table_name: "profiles",
    record_id: userId,
    metadata: { assigned_role: role },
  });
  if (auditError) return reply(req, 500, { error: "Role was updated but the audit record failed. Suspend launch and investigate.", detail: auditError.message });

  return reply(req, 200, { success: true, user_id: userId, role, message: "Staff role provisioned and audit event recorded." });
});
