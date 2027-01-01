// What a page can do beyond being read. Without this file every plugin, every room and every command is still there; what only
// works with it is hidden until now.

const root = document.documentElement;
const byId = (id) => document.getElementById(id);

// A private window may refuse to remember anything.
const memory = {
  get(name) { try { return localStorage.getItem(name); } catch { return null; } },
  set(name, value) { try { localStorage.setItem(name, value); return true; } catch { return false; } },
  forget(name) { try { localStorage.removeItem(name); } catch { /* then there is nothing to forget */ } },
};

// --- light and dark

const look = byId("look");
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
  memory.set("look", target.value);
});

// --- commands

if (navigator.clipboard) {
  for (const block of document.querySelectorAll("[data-copy]")) {
    const button = document.createElement("button");
    button.type = "button";
    button.className = "copy";
    button.textContent = "Copy";
    button.addEventListener("click", async () => {
      try {
        await navigator.clipboard.writeText(block.querySelector("code").textContent);
        button.textContent = "Copied";
      } catch {
        button.textContent = "Not allowed";
      }
      setTimeout(() => { button.textContent = "Copy"; }, 2000);
    });
    block.append(button);
  }
}

// --- looking around

const filter = byId("filter");
if (filter) {
  const rooms = [...document.querySelectorAll("[data-room]")];
  const fold = (text) => text.normalize("NFKD").replace(/\p{Mn}/gu, "").toLowerCase(); // as in filter.rb

  // Every word has to be there, in any order. A plugin can stand in two rooms, and counts once.
  const show = () => {
    const words = fold(filter.elements.words.value).split(/\s+/).filter(Boolean);
    const task = filter.elements.task.value;
    const found = new Set();
    for (const room of rooms) {
      const open = !task || room.id === task;
      let any = false;
      for (const plugin of room.querySelectorAll("[data-words]")) {
        const fits = open && words.every((word) => plugin.dataset.words.includes(word));
        plugin.hidden = !fits;
        if (fits) { any = true; found.add(plugin.dataset.name); }
      }
      room.hidden = !any;
    }
    byId("nothing").hidden = found.size > 0;
    byId("count").textContent = found.size === 1 ? "One plugin" : `${found.size} plugins`;
  };

  // The address of the page keeps what was asked for, so that it survives "back" and can be given to somebody.
  const remember = () => {
    const asked = new URLSearchParams();
    for (const name of ["words", "task"]) if (filter.elements[name].value) asked.set(name, filter.elements[name].value);
    history.replaceState(null, "", asked.size ? `?${asked}` : location.pathname);
  };

  const asked = new URLSearchParams(location.search);
  filter.elements.words.value = asked.get("words") || "";
  for (const choice of filter.elements.task) choice.checked = choice.value === (asked.get("task") || "");
  if (!filter.elements.task.value) filter.elements.task[0].checked = true;
  filter.addEventListener("input", () => { show(); remember(); });
  filter.addEventListener("submit", (event) => event.preventDefault());
  // A link on the rope leads to a room, which must not be hidden then.
  for (const link of document.querySelectorAll(".stations a[href^='#']")) {
    link.addEventListener("click", () => { filter.reset(); show(); remember(); });
  }
  filter.hidden = false;
  show();
}

// --- open in my Belay

const open = byId("open");
if (open) {
  const NAME = "belay-address";
  const link = byId("openLink");
  const ask = byId("openAsk");
  const dialog = byId("openDialog");
  const input = byId("openInput");
  const wrong = byId("openWrong");

  // Only the beginning of an address: its scheme, name and port. So a copied address of any page of Belay will do, and nothing
  // secret that stands in it is kept.
  const origin = (text) => {
    try {
      const url = new URL(text.trim());
      return ["http:", "https:"].includes(url.protocol) && !url.username && !url.password ? url.origin : null;
    } catch {
      return null;
    }
  };

  const show = (address) => {
    link.hidden = byId("openKnown").hidden = !address;
    ask.hidden = Boolean(address);
    if (address) link.href = address + open.dataset.path;
    else link.removeAttribute("href");
    byId("openAddress").textContent = address || "";
  };

  const question = () => {
    wrong.textContent = "";
    byId("openSaid").textContent = "";
    input.removeAttribute("aria-invalid");
    input.value = origin(memory.get(NAME) || "") || "";
    dialog.showModal();
    input.select();
  };

  ask.addEventListener("click", question);
  byId("openChange").addEventListener("click", question);
  byId("openCancel").addEventListener("click", () => dialog.close());
  byId("openForget").addEventListener("click", () => {
    memory.forget(NAME);
    show(null);
    byId("openSaid").textContent = "Forgotten.";
    ask.focus();
  });
  byId("openForm").addEventListener("submit", (event) => {
    event.preventDefault();
    const address = origin(input.value);
    if (!address) {
      wrong.textContent = "This is not the address of a page. It begins with http:// or https://, and holds no password.";
      input.setAttribute("aria-invalid", "true");
      input.focus();
      return;
    }
    const kept = memory.set(NAME, address);
    dialog.close();
    show(address);
    if (!kept) byId("openSaid").textContent = "This browser does not remember it, so the next page will ask again.";
    link.click();
    link.focus();
  });
  addEventListener("storage", ({ key }) => { if (key === NAME) show(origin(memory.get(NAME) || "")); });

  show(origin(memory.get(NAME) || ""));
}
