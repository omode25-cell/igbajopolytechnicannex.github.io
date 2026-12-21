import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const allowedOrigin = Deno.env.get("ALLOWED_ORIGIN") ?? "";
const allowedHosts = ["igbajopolytechnic.edu.ng", "eportal.igbajopolytechnic.edu.ng"];
const cors = (origin: string) => ({
  "Access-Control-Allow-Origin": origin === allowedOrigin && allowedOrigin ? origin : "null",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
  "Vary": "Origin",
  "Content-Type": "application/json",
});
const reply = (req: Request, status: number, body: Record<string, unknown>) =>
  new Response(JSON.stringify(body), { status, headers: cors(req.headers.get("Origin") ?? "") });
const parseMap = (raw: string) => {
  try { const value = JSON.parse(raw || "{}"); return value && typeof value === "object" && !Array.isArray(value) ? value : {}; }
  catch { return {}; }
};
const safeEndpoint = (value: unknown) => {
  if (typeof value !== "string") return null;
  try {
    const url = new URL(value);
    if (url.protocol !== "https:" || !allowedHosts.some(host => url.hostname === host || url.hostname.endsWith("." + host))) return null;
    return url;
  } catch { return null; }
};

Deno.serve(async (req: Request) => {
  const origin = req.headers.get("Origin") ?? "";
  if (!allowedOrigin) return reply(req, 503, { error: "ALLOWED_ORIGIN is not configured." });
  if (origin !== allowedOrigin) return reply(req, 403, { error: "Origin is not authorised." });
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors(origin) });
  if (req.method !== "POST") return reply(req, 405, { error: "POST only." });

  const url = Deno.env.get("SUPABASE_URL") ?? "";
  const anon = Deno.env.get("SUPABASE_ANON_KEY") ?? "";
  const service = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
  if (!url || !anon || !service) return reply(req, 503, { error: "Institutional Supabase function secrets are incomplete." });
  const token = (req.headers.get("Authorization") ?? "").replace(/^Bearer\s+/i, "");
  if (!token) return reply(req, 401, { error: "A signed-in ICT session is required." });

  const caller = createClient(url, anon, { auth: { persistSession: false, autoRefreshToken: false } });
  const { data: auth, error: authError } = await caller.auth.getUser(token);
  if (authError || !auth.user) return reply(req, 401, { error: "Session is invalid or expired." });
  const admin = createClient(url, service, { auth: { persistSession: false, autoRefreshToken: false } });
  const { data: actor, error: actorError } = await admin.from("profiles").select("role,is_active").eq("id", auth.user.id).maybeSingle();
  if (actorError || !actor || actor.is_active !== true || !["ict_admin", "super_admin"].includes(actor.role)) {
    return reply(req, 403, { error: "Only an active ICT Administrator or Super Administrator may use this bridge." });
  }

  let body: { action?: string; system?: string; resource?: string };
  try { body = await req.json(); } catch { return reply(req, 400, { error: "Request body must be valid JSON." }); }
  const systems = {
    mother_site: { label: "Institutional website", env: "MOTHER_SITE_READ_ENDPOINTS", token: "MOTHER_SITE_API_TOKEN" },
    eportal: { label: "Admissions e-portal", env: "EPORTAL_READ_ENDPOINTS", token: "EPORTAL_API_TOKEN" },
  } as const;
  const systemKey = body.system as keyof typeof systems;
  if (!Object.prototype.hasOwnProperty.call(systems, systemKey)) return reply(req, 400, { error: "Select mother_site or eportal." });
  const system = systems[systemKey];
  const endpoints = parseMap(Deno.env.get(system.env) ?? "");
  if (body.action === "status") {
    return reply(req, 200, { success: true, system: systemKey, label: system.label, configured: Object.keys(endpoints).length > 0, availableResources: Object.keys(endpoints), mode: "read_only", message: Object.keys(endpoints).length ? "Approved read-only endpoint names are configured." : "Awaiting the institution's API documentation and approved endpoint allowlist." });
  }
  if (body.action !== "read") return reply(req, 400, { error: "Supported actions are status and read. Writes are disabled until the institution approves an API contract." });
  const resource = String(body.resource ?? "");
  if (!/^[a-z][a-z0-9_]{1,50}$/.test(resource) || typeof endpoints[resource] !== "string") return reply(req, 404, { error: "This resource is not in the approved endpoint allowlist." });
  const endpoint = safeEndpoint(endpoints[resource]);
  if (!endpoint) return reply(req, 400, { error: "Configured endpoint must use HTTPS on an approved institutional domain." });
  const apiToken = Deno.env.get(system.token) ?? "";
  if (!apiToken) return reply(req, 503, { error: "The institutional API credential has not been configured in Edge Function secrets." });
  const controller = new AbortController();
  const timeout = setTimeout(() => controller.abort(), 10000);
  try {
    const response = await fetch(endpoint, { method: "GET", headers: { "Accept": "application/json", "Authorization": "Bearer " + apiToken }, signal: controller.signal, redirect: "error" });
    const contentType = response.headers.get("content-type") ?? "";
    if (!response.ok) return reply(req, 502, { error: "Mother-site API returned HTTP " + response.status + ".", upstreamStatus: response.status });
    if (!contentType.includes("application/json")) return reply(req, 502, { error: "Only JSON API responses are accepted." });
    const textBody = await response.text();
    if (textBody.length > 1000000) return reply(req, 502, { error: "Upstream response exceeds the 1 MB safety limit." });
    let data: unknown;
    try { data = JSON.parse(textBody); } catch { return reply(req, 502, { error: "Upstream response is not valid JSON." }); }
    return reply(req, 200, { success: true, system: systemKey, resource, data, retrievedAt: new Date().toISOString(), mode: "read_only" });
  } catch (error) {
    return reply(req, 502, { error: error instanceof Error && error.name === "AbortError" ? "Institutional API timed out." : "Could not reach the institutional API." });
  } finally { clearTimeout(timeout); }
});
