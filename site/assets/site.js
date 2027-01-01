// What a page can do beyond being read. Without this file every page is complete: the lists, the diagrams and all links work.

const root = document.documentElement;
const byId = (id) => document.getElementById(id);

// --- light and dark

const look = byId("siteLook");
function choose(value) {
  if (value === "auto") delete root.dataset.look;
  else root.dataset.look = value;
  for (const button of look.children) button.setAttribute("aria-pressed", String(button.value === value));
}
choose(root.dataset.look || "auto");
look.hidden = false;
look.addEventListener("click", ({ target }) => {
  if (!target.value) return;
  choose(target.value);
  try { localStorage.look = target.value; } catch { /* a private window remembers nothing */ }
});

// --- code

// Of a talk with a shell only what one types, without its answers.
function typed(block) {
  const text = block.querySelector("code").textContent;
  if (block.dataset.language !== "console") return text;
  return text.split("\n").filter((line) => line.startsWith("$ ")).map((line) => line.slice(2)).join("\n") + "\n";
}

if (navigator.clipboard) {
  for (const block of document.querySelectorAll(".prose .code:not(.code-drawing)")) {
    const button = document.createElement("button");
    button.type = "button";
    button.className = "copy";
    button.textContent = "Copy";
    button.addEventListener("click", async () => {
      try {
        await navigator.clipboard.writeText(typed(block));
        button.textContent = "Copied";
      } catch {
        button.textContent = "Not allowed";
      }
      button.classList.add("copied");
      setTimeout(() => { button.textContent = "Copy"; button.classList.remove("copied"); }, 2000);
    });
    block.append(button);
  }
}

// Whoever has no mouse has to reach what is wider than the page.
for (const box of document.querySelectorAll("pre")) if (box.scrollWidth > box.clientWidth) box.tabIndex = 0;

// --- the parts of a page

const parts = byId("siteParts");
if (parts) {
  const list = parts.querySelector("ol");
  const links = [...list.querySelectorAll("a")];
  const headings = links.map((link) => byId(decodeURIComponent(link.hash.slice(1))));
  let here = null;
  const follow = () => {
    const line = innerHeight * 0.3;
    const atEnd = scrollY + innerHeight >= root.scrollHeight - 4;
    const passed = headings.filter((heading) => heading.getBoundingClientRect().top < line).length;
    const now = links[atEnd ? links.length - 1 : Math.max(passed - 1, 0)];
    if (now === here) return;
    here?.removeAttribute("aria-current");
    here = now;
    here.setAttribute("aria-current", "true");
    list.style.setProperty("--length", `${here.parentElement.offsetTop}px`);
    if (parts.scrollHeight > parts.clientHeight) parts.scrollTop = here.offsetTop + here.parentElement.offsetTop - parts.clientHeight / 2;
  };
  let waiting = false;
  addEventListener("scroll", () => {
    if (waiting) return;
    waiting = true;
    requestAnimationFrame(() => { waiting = false; follow(); });
  }, { passive: true });
  follow();
  list.addEventListener("click", () => { if (parts.matches(":popover-open")) parts.hidePopover(); });
}
const current = document.querySelector("#sitePages [aria-current]");
if (current) byId("sitePages").scrollTop = current.offsetTop - innerHeight / 2;

// --- the fall

const again = byId("siteAgain");
if (again && matchMedia("(prefers-reduced-motion: no-preference)").matches) {
  again.hidden = false;
  again.addEventListener("click", () => {
    for (const animation of document.querySelector(".opening").getAnimations({ subtree: true })) {
      animation.cancel();
      animation.play();
    }
  });
}

// --- search

const search = byId("siteSearch");
const words = byId("siteWords");
const found = byId("siteFound");
const results = byId("siteResults");
const MOST = 12;
let index = null;

async function open() {
  if (search.open) return;
  search.showModal();
  words.select();
  if (index) return;
  try {
    const answer = await fetch(search.dataset.index);
    if (!answer.ok) throw new Error(answer.status);
    index = (await answer.json()).flatMap(([title, address, area, parts]) => parts.map(([id, name, text]) => ({
      title, name, area, text, address: id ? `${address}#${id}` : address,
      inTitle: title.toLowerCase(), inName: name.toLowerCase(), inText: text.toLowerCase(),
    })));
    show();
  } catch {
    found.textContent = "The search could not be loaded. Is there a connection?";
  }
}

// Every word has to be there. The title counts more than a heading, and a heading more than the text.
function score(part, wanted) {
  let sum = 0;
  for (const word of wanted) {
    const starts = new RegExp(`(^|[^\\p{L}\\p{N}])${RegExp.escape ? RegExp.escape(word) : word.replace(/[^\p{L}\p{N}]/gu, "\\$&")}`, "u");
    const points = (starts.test(part.inTitle) ? 6 : 0) + (starts.test(part.inName) ? 8 : 0) + (starts.test(part.inText) ? 2 : part.inText.includes(word) ? 1 : 0);
    if (!points) return 0;
    sum += points;
  }
  return (sum + (part.name === part.title ? 1 : 0)) * (part.area === "Inside" ? 0.6 : 1); // most people who search look after a server
}

function show() {
  if (!index) return;
  const wanted = words.value.toLowerCase().split(/\s+/).filter(Boolean);
  results.replaceChildren();
  if (!wanted.length) { found.textContent = "One or two words are enough."; return; }
  const hits = index.map((part) => [score(part, wanted), part]).filter(([points]) => points).sort(([a], [b]) => b - a);
  found.textContent = hits.length === 0 ? "Nothing was found. Try another word, or fewer." : hits.length === 1 ? "One place" : hits.length > MOST ? `The best ${MOST} of ${hits.length} places` : `${hits.length} places`;
  results.append(...hits.slice(0, MOST).map(([, part]) => entry(part, wanted)));
}

function entry(part, wanted) {
  const item = document.createElement("li");
  const link = document.createElement("a");
  const name = document.createElement("strong");
  const place = document.createElement("span");
  const text = document.createElement("p");
  link.href = part.address;
  name.textContent = part.name;
  place.textContent = part.name === part.title ? ` in ${part.area}` : ` in ${part.title}, ${part.area}`;
  text.append(...marked(around(part, wanted), wanted));
  link.append(name, place, text);
  item.append(link);
  return item;
}

// The sentence around the first word that was found.
function around({ text, inText }, wanted) {
  const at = Math.min(...wanted.map((word) => inText.indexOf(word)).filter((place) => place >= 0), Infinity);
  const from = at === Infinity || at < 60 ? 0 : text.indexOf(" ", at - 60) + 1;
  const more = from + 170 < text.length;
  const part = more ? text.slice(from, text.lastIndexOf(" ", from + 170)) : text.slice(from);
  return (from ? "… " : "") + part + (more ? " …" : "");
}

function marked(text, wanted) {
  const pattern = new RegExp(`(${wanted.map((word) => word.replace(/[.*+?^${}()|[\]\\]/g, "\\$&")).join("|")})`, "gi");
  return text.split(pattern).map((piece, i) => {
    if (i % 2 === 0) return piece;
    const mark = document.createElement("mark");
    mark.textContent = piece;
    return mark;
  });
}

byId("siteFind").hidden = false;
byId("siteFind").addEventListener("click", open);
words.addEventListener("input", show);
document.addEventListener("keydown", (event) => {
  const writes = event.target.closest?.("input, textarea, select, [contenteditable]");
  if ((event.key === "/" && !writes && !event.ctrlKey && !event.metaKey && !event.altKey) || (event.key === "k" && (event.metaKey || event.ctrlKey))) {
    event.preventDefault();
    open();
  }
});
search.addEventListener("keydown", (event) => {
  const links = [...results.querySelectorAll("a")];
  const at = links.indexOf(document.activeElement);
  if (event.key === "Enter" && event.target === words) {
    event.preventDefault(); // it would close the form
    links[0]?.click();
  } else if (event.key === "ArrowDown" && links.length) {
    event.preventDefault();
    links[Math.min(at + 1, links.length - 1)].focus();
  } else if (event.key === "ArrowUp" && at >= 0) {
    event.preventDefault();
    (links[at - 1] || words).focus();
  }
});
search.addEventListener("click", (event) => {
  if (event.target === search || event.target.closest("#siteResults a")) search.close();
});
