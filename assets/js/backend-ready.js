/* Igbajo Polytechnic backend adapter.
 * Loads the Supabase browser SDK only after approved public config is present.
 * All authorization is enforced by database RLS; UI role checks are not security.
 */
(function () {
  "use strict";
  const cfg = window.IGBAJO_BACKEND_CONFIG || {};
  const state = { configured: Boolean(cfg.supabaseUrl && cfg.supabaseAnonKey), client: null, sdkLoaded: false };
  let sdkPromise;

  function loadSdk() {
    if (window.supabase && window.supabase.createClient) {
      state.sdkLoaded = true;
      return Promise.resolve(window.supabase);
    }
    if (!sdkPromise) {
      sdkPromise = new Promise((resolve, reject) => {
        const script = document.createElement("script");
        script.src = "https://cdn.jsdelivr.net/npm/@supabase/supabase-js@2/dist/umd/supabase.js";
        script.async = true;
        script.onload = () => {
          if (!window.supabase || !window.supabase.createClient) return reject(new Error("Supabase SDK did not initialise."));
          state.sdkLoaded = true;
          resolve(window.supabase);
        };
        script.onerror = () => reject(new Error("Could not load the Supabase SDK. Check network/CDN access."));
        document.head.appendChild(script);
      });
    }
    return sdkPromise;
  }

  async function init() {
    if (!state.configured) return { ready: false, reason: "Project URL and public anon key have not been configured." };
    const sdk = await loadSdk();
    state.client = sdk.createClient(cfg.supabaseUrl, cfg.supabaseAnonKey, {
      auth: { persistSession: true, autoRefreshToken: true, detectSessionInUrl: true }
    });
    const { error } = await state.client.auth.getSession();
    if (error) throw error;
    return { ready: true };
  }

  function requireClient() {
    if (!state.client) throw new Error("The institutional backend is not configured or has not initialised.");
    return state.client;
  }

  async function signUp({ email, password, fullName }) {
    const client = requireClient();
    return client.auth.signUp({ email, password, options: { data: { full_name: fullName } } });
  }
  async function signIn({ email, password }) {
    return requireClient().auth.signInWithPassword({ email, password });
  }
  async function signOut() { return requireClient().auth.signOut(); }
  async function getSession() { return requireClient().auth.getSession(); }

  async function createApplicationDraft({ entryType, programmeId, intake }) {
    const client = requireClient();
    const { data: { user }, error: userError } = await client.auth.getUser();
    if (userError) throw userError;
    if (!user) throw new Error("Sign in before starting an application.");
    return client.from("applications").insert({
      applicant_id: user.id, entry_type: entryType, programme_id: programmeId || null,
      intake: intake || null, status: "draft"
    }).select().single();
  }

  async function listMyApplications() {
    return requireClient().from("applications").select("id,application_number,entry_type,intake,status,created_at,updated_at").order("created_at", { ascending: false });
  }

  async function uploadMyDocument({ file, documentType, applicationId }) {
    const client = requireClient();
    const { data: { user }, error: userError } = await client.auth.getUser();
    if (userError) throw userError;
    if (!user) throw new Error("Sign in before uploading documents.");
    if (!(file instanceof File)) throw new Error("Choose a valid document file.");
    const allowed = ["application/pdf", "image/jpeg", "image/png"];
    if (!allowed.includes(file.type)) throw new Error("Only PDF, JPEG and PNG files are accepted.");
    if (file.size > 10 * 1024 * 1024) throw new Error("File exceeds the 10 MB initial limit.");
    const safeName = file.name.replace(/[^a-zA-Z0-9._-]/g, "_");
    const path = user.id + "/" + crypto.randomUUID() + "-" + safeName;
    const bucket = cfg.storageBucket || "student-private-documents";
    const uploaded = await client.storage.from(bucket).upload(path, file, { upsert: false, contentType: file.type });
    if (uploaded.error) throw uploaded.error;
    const record = await client.from("document_records").insert({
      owner_id: user.id, application_id: applicationId || null,
      document_type: documentType, storage_path: path, original_filename: file.name,
      mime_type: file.type, file_size_bytes: file.size
    }).select().single();
    if (record.error) {
      await client.storage.from(bucket).remove([path]);
      throw record.error;
    }
    return record;
  }

  async function readiness() {
    const result = { configured: state.configured, sdkLoaded: state.sdkLoaded, authenticated: false, database: false, message: "" };
    if (!state.configured) {
      result.message = "Waiting for the approved Supabase project URL and anon key.";
      return result;
    }
    try {
      await init();
      const session = await getSession();
      result.authenticated = Boolean(session.data && session.data.session);
      const probe = await state.client.from("programmes").select("id", { head: true, count: "exact" });
      if (probe.error) throw probe.error;
      result.database = true;
      result.message = "Supabase connection and public programme-table access are responding.";
    } catch (error) {
      result.message = error.message || "Backend connection check failed.";
    }
    return result;
  }

  window.IgbajoBackend = Object.freeze({
    init, readiness, signUp, signIn, signOut, getSession,
    createApplicationDraft, listMyApplications, uploadMyDocument
  });
})();
