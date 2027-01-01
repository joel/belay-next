// Keeps an open page fresh. Every page and every button works without this file.
//
// Every two seconds it asks for one number. When that is another one than the page was drawn with, it fetches the same
// page again and changes only what differs. So the focus, open notes and the scroll position stay, and the line moves
// from where it was instead of being drawn anew.

const main = document.getElementById("main");
const lost = document.getElementById("lost");
const log = () => document.getElementById("log");

const EVERY = 2000;
const ANYWAY = 60000; // "12 minutes ago" gets old without any change

let pulse = document.documentElement.dataset.pulse;
let drawn = Date.now();
let busy = false;

async function look() {
  if (busy || document.hidden || !("live" in main.dataset)) return;
  busy = true;
  try {
    const answer = await fetch("/pulse", { redirect: "manual" });
    if (answer.type === "opaqueredirect") return location.reload(); // signed out somewhere else
    const now = String((await answer.json()).pulse);
    lost.hidden = true;
    if (now !== pulse || Date.now() - drawn > ANYWAY) await refresh();
  } catch {
    lost.hidden = false;
  } finally {
    busy = false;
  }
}

async function refresh() {
  const asked = location.href;
  const address = new URL(asked);
  const last = log()?.dataset.last;
  if (last) address.searchParams.set("after", last);
  const answer = await fetch(address);
  if (answer.redirected) return location.reload();
  const fresh = new DOMParser().parseFromString(await answer.text(), "text/html");
  if (location.href !== asked) return; // somebody went on typing, and the next answer is on its way
  if (!fresh.getElementById("main")) return; // not a page of Belay; look again later
  const follows = log() && atEnd(log());
  document.title = fresh.title;
  morph(document.querySelector(".top"), fresh.querySelector(".top"));
  morph(main, fresh.getElementById("main"));
  if (follows) log()?.scrollTo(0, log().scrollHeight);
  pulse = document.documentElement.dataset.pulse = fresh.documentElement.dataset.pulse;
  drawn = Date.now();
}

const atEnd = (box) => box.scrollTop + box.clientHeight > box.scrollHeight - 24;

// What the visitor did to an element is theirs: an open note stays open, a tick stays ticked. A hidden field is ours:
// it names the release that the button is about.
const THEIRS = new Set(["DETAILS open", "INPUT value", "INPUT checked"]);
const theirs = (element, name) => element.type !== "hidden" && THEIRS.has(element.nodeName + " " + name);

// Makes the old element look like the new one, and keeps whatever is the same.
function morph(old, fresh) {
  if (old.isEqualNode(fresh)) return;
  if (old.nodeType !== Node.ELEMENT_NODE) { old.nodeValue = fresh.nodeValue; return; }
  for (const { name } of [...old.attributes]) {
    if (!fresh.hasAttribute(name) && !theirs(old, name)) old.removeAttribute(name);
  }
  for (const { name, value } of fresh.attributes) {
    if (old.getAttribute(name) !== value && !theirs(old, name)) old.setAttribute(name, value);
  }
  if (old.id === "log") return append(old, fresh);

  let at = old.firstChild;
  for (const child of [...fresh.childNodes]) {
    const same = partner(at, child);
    if (same) {
      while (at !== same) at = drop(at);
      morph(same, child);
      at = same.nextSibling;
    } else {
      old.insertBefore(document.importNode(child, true), at);
    }
  }
  while (at) at = drop(at);
}

// The next old neighbour that is the same thing: by its id, and otherwise by its kind.
function partner(at, child) {
  for (let node = at; node; node = node.nextSibling) {
    if (node.nodeName !== child.nodeName) { if (child.id) continue; return null; }
    if ((node.id || "") === (child.id || "")) return node;
    if (!child.id) return null;
  }
  return null;
}

function drop(node) {
  const next = node.nextSibling;
  node.remove();
  return next;
}

// The fresh page holds only the lines after the ones that are here.
function append(old, fresh) {
  for (const line of [...fresh.children]) {
    if (!document.getElementById(line.id)) old.append(document.importNode(line, true));
  }
  old.dataset.last = old.lastElementChild?.id.replace("log-", "") || "";
}

// --- what a page with plugins can do besides

document.documentElement.dataset.script = ""; // for the style: some buttons only work from here on

// Looking around: the same form, sent while somebody types. The address keeps what was asked for.
let typed;
document.addEventListener("input", ({ target }) => {
  if (target.form?.id !== "filter") return;
  clearTimeout(typed);
  typed = setTimeout(() => {
    const asked = new URLSearchParams([...new FormData(target.form)].filter(([, value]) => value));
    history.replaceState(null, "", asked.size ? `/plugins?${asked}` : "/plugins");
    refresh().catch(() => { lost.hidden = false; });
  }, 200);
});

// A page at home often has no https, and there a browser has no clipboard. The old way still works.
async function copy(text) {
  try {
    await navigator.clipboard.writeText(text.textContent);
    return true;
  } catch {
    getSelection().selectAllChildren(text);
    return document.execCommand("copy");
  }
}
document.addEventListener("click", async ({ target }) => {
  if (!target.matches(".copy")) return;
  target.textContent = (await copy(target.parentElement.querySelector("code"))) ? "Copied" : "Press Ctrl+C";
  setTimeout(() => { target.textContent = "Copy"; }, 2000);
});

// The address leads to the question, and a browser does not go on into the field by itself.
addEventListener("load", () => setTimeout(() => document.querySelector("[aria-invalid=true]")?.focus()));

// Fetching a plugin can take a minute. The button says so, and cannot be pressed twice.
document.addEventListener("submit", ({ target }) => {
  const button = target.dataset.busy && target.querySelector(".button-main");
  if (!button) return;
  button.dataset.label = button.textContent;
  button.textContent = target.dataset.busy;
  button.disabled = true;
});
addEventListener("pageshow", () => {
  for (const button of document.querySelectorAll("[data-label]")) {
    button.textContent = button.dataset.label;
    button.disabled = false;
  }
});

// A run that goes on is read from its end, a report from its beginning.
if (document.querySelector(".stage-now")) log()?.scrollTo(0, log().scrollHeight);
setInterval(look, EVERY);
document.addEventListener("visibilitychange", look);
