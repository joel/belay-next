// Opens pages in Google Chrome without a window, and takes a picture of each. Used by site/lib/site/camera.rb.
//   node camera.mjs jobs.json      [{ url, look, file, width, height, scale }]
// It needs nothing but Node, and talks with Chrome in its own language, the DevTools Protocol.

import { spawn } from "node:child_process";
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";

const CHROME = process.env.CHROME ?? (process.platform === "darwin" ? "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" : "google-chrome");
const jobs = JSON.parse(readFileSync(process.argv[2], "utf8"));

const profile = mkdtempSync(join(tmpdir(), "belay-camera-"));
const chrome = spawn(CHROME, ["--headless=new", "--remote-debugging-port=0", `--user-data-dir=${profile}`, "--no-first-run", "--hide-scrollbars", "about:blank"]);

// Chrome says on stderr where it listens.
const browser = await new Promise((resolve, reject) => {
  let said = "";
  chrome.stderr.on("data", (text) => {
    said += text;
    const address = said.match(/ws:\/\/\S+/);
    if (address) resolve(new URL(address[0]));
  });
  chrome.on("error", reject);
  chrome.on("exit", () => reject(new Error(`Chrome ended: ${said}`)));
});

const tab = await (await fetch(`http://${browser.host}/json/new?about:blank`, { method: "PUT" })).json();
const socket = new WebSocket(tab.webSocketDebuggerUrl);
await new Promise((resolve) => { socket.onopen = resolve; });

const waiting = new Map();
const loaded = [];
let last = 0;
socket.onmessage = ({ data }) => {
  const { id, method, result, error } = JSON.parse(data);
  if (method === "Page.loadEventFired") loaded.splice(0).forEach((resolve) => resolve());
  if (id) error ? waiting.get(id).reject(new Error(error.message)) : waiting.get(id).resolve(result);
};
const ask = (method, params = {}) => new Promise((resolve, reject) => {
  waiting.set(++last, { resolve, reject });
  socket.send(JSON.stringify({ id: last, method, params }));
});

await ask("Page.enable");
for (const { url, look, file, width, height, scale } of jobs) {
  await ask("Emulation.setDeviceMetricsOverride", { width, height, deviceScaleFactor: scale, mobile: width < 500 });
  await ask("Emulation.setEmulatedMedia", { features: [{ name: "prefers-color-scheme", value: look }, { name: "prefers-reduced-motion", value: "reduce" }] });
  const ready = new Promise((resolve) => loaded.push(resolve));
  await ask("Page.navigate", { url });
  await ready;
  await ask("Runtime.evaluate", { expression: "document.fonts.ready.then(() => 1)", awaitPromise: true });
  const format = file.endsWith(".png") ? { format: "png" } : { format: "webp", quality: 82 };
  const { data } = await ask("Page.captureScreenshot", format);
  writeFileSync(file, Buffer.from(data, "base64"));
}

chrome.removeAllListeners("exit");
const ended = new Promise((resolve) => chrome.on("exit", resolve));
await ask("Browser.close").catch(() => {});
await ended;
rmSync(profile, { recursive: true, force: true, maxRetries: 5 });
process.exit(0);
