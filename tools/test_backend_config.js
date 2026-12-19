"use strict";
const fs = require("node:fs");
const vm = require("node:vm");
const source = fs.readFileSync("assets/js/backend-ready.js", "utf8");
const window = { IGBAJO_BACKEND_CONFIG: {} };
vm.runInNewContext(source, {
  window,
  URL,
  Promise,
  atob: value => Buffer.from(value, "base64").toString("binary"),
  setTimeout,
  clearTimeout,
  document: {}
});
const api = window.IgbajoBackend;
function mustThrow(fn, phrase) {
  let thrown = false;
  try { fn(); } catch (error) {
    thrown = true;
    if (!String(error.message).toLowerCase().includes(phrase.toLowerCase())) {
      throw new Error("Expected error containing " + phrase + ", received: " + error.message);
    }
  }
  if (!thrown) throw new Error("Expected validation failure containing: " + phrase);
}
mustThrow(() => api.configure({ supabaseUrl: "http://demo.supabase.co", supabaseAnonKey: "public" }), "https");
mustThrow(() => api.configure({ supabaseUrl: "https://example.com", supabaseAnonKey: "public" }), "supabase.co");
mustThrow(() => api.configure({ supabaseUrl: "https://demo.supabase.co", supabaseAnonKey: "sb_secret_do_not_use" }), "secret key");
const payload = Buffer.from(JSON.stringify({ role: "service_role" })).toString("base64url");
mustThrow(() => api.configure({ supabaseUrl: "https://demo.supabase.co", supabaseAnonKey: "header." + payload + ".signature" }), "service-role");
const configured = api.configure({
  supabaseUrl: "https://demo.supabase.co/",
  supabaseAnonKey: "sb_publishable_example_public_key"
});
if (!configured.configured || configured.projectUrl !== "https://demo.supabase.co") {
  throw new Error("Valid public Supabase configuration was not accepted.");
}
console.log("Supabase connection configuration tests passed (URL validation, secret-key rejection, service-role JWT rejection, public-key acceptance).");
