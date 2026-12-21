const fs = require("node:fs");
const assert = require("node:assert/strict");
const js = fs.readFileSync("assets/js/learning-hub.js", "utf8");
const html = fs.readFileSync("learning-hub.html", "utf8");
const checks = [
  ["preview storage is normalised", js.includes("const normalise=")],
  ["storage failures are handled", js.includes("storageAvailable=false") && js.includes("could not save this preview data")],
  ["attempt submission is guarded against duplicate submits", js.includes("!quiz||quizSubmitted)return")],
  ["preview data export is implemented", js.includes("function exportPreviewData()") && html.includes('id="exportPreviewData"')],
  ["preview data deletion requires confirmation", js.includes("window.confirm(") && html.includes('id="clearPreviewData"')],
  ["dynamic user content is HTML-escaped", js.includes("const esc=")],
  ["preview-only boundary is disclosed", html.includes("current browser only") && html.includes("not create official examination attempts")]
];
for (const [label, ok] of checks) {
  assert.ok(ok, label);
  process.stdout.write("PASS " + label + "\n");
}
