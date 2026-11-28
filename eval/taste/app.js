// A blind reading: two anonymous replies to one of the reader's own messages at a time; the
// reader picks one or calls them the same. Picks are kept in this browser (localStorage) and
// saved to a file when the reader asks; only a page made to send them (`send()`) sends them
// anywhere, and then only them.

// ---- logic (no page needed; tested under Node) ----

/** A small seeded generator (mulberry32): the same seed gives the same order again. */
function seeded(seed) {
  let a = seed >>> 0;
  return function () {
    a = (a + 0x6D2B79F5) >>> 0;
    let t = a;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

function shuffled(list, random) {
  const out = list.slice();
  for (let i = out.length - 1; i > 0; i--) {
    const j = Math.floor(random() * (i + 1));
    [out[i], out[j]] = [out[j], out[i]];
  }
  return out;
}

/** One pair of players for each item, every pair of players as often as the others (within one),
 *  each player as often on the left as on the right as chance allows. Items keep their order
 *  shuffled by the seed. A pair needs both replies to the item; an item no wanted pair can be
 *  made for takes another pair, or is left out. */
function schedule(items, players, seed) {
  const random = seeded(seed);
  const pairs = [];
  for (let i = 0; i < players.length; i++) for (let j = i + 1; j < players.length; j++) pairs.push([players[i], players[j]]);
  const used = new Map(pairs.map(pair => [pair.join("\u0000"), 0]));
  const trials = [];
  for (const item of shuffled(items, random)) {
    const able = pairs.filter(([a, b]) => item.replies[a] != null && item.replies[b] != null);
    if (!able.length) continue;
    const least = Math.min(...able.map(pair => used.get(pair.join("\u0000"))));
    const choice = shuffled(able.filter(pair => used.get(pair.join("\u0000")) === least), random)[0];
    used.set(choice.join("\u0000"), least + 1);
    const [left, right] = random() < 0.5 ? choice : [choice[1], choice[0]];
    trials.push({ item: item.id, left, right });
  }
  return trials;
}

/** Each player's wins, ties and losses over the picks made. */
function tally(picks, players) {
  const rows = new Map(players.map(player => [player, { player, wins: 0, ties: 0, losses: 0 }]));
  for (const pick of picks) {
    if (pick.pick === "skip") continue;
    const left = rows.get(pick.left), right = rows.get(pick.right);
    if (!left || !right) continue;
    if (pick.pick === "tie") { left.ties++; right.ties++; }
    else if (pick.pick === "left") { left.wins++; right.losses++; }
    else { right.wins++; left.losses++; }
  }
  return [...rows.values()];
}

/** Bradley-Terry strengths from the picks, a tie counted as half a win each way (as Chatbot
 *  Arena's ranking does), with a faint prior game between every two players so that one who
 *  has only won or only lost still gets a finite strength. Returns {player: strength}, the
 *  strengths' geometric mean 1. */
function strengths(picks, players) {
  const index = new Map(players.map((player, i) => [player, i]));
  const n = players.length, prior = 0.1;
  const wins = Array.from({ length: n }, () => new Array(n).fill(0));   // wins[i][j]: i over j
  for (let i = 0; i < n; i++) for (let j = 0; j < n; j++) if (i !== j) wins[i][j] = prior / 2;
  for (const pick of picks) {
    if (pick.pick === "skip" || !index.has(pick.left) || !index.has(pick.right)) continue;
    const l = index.get(pick.left), r = index.get(pick.right);
    if (pick.pick === "tie") { wins[l][r] += 0.5; wins[r][l] += 0.5; }
    else if (pick.pick === "left") wins[l][r] += 1;
    else wins[r][l] += 1;
  }
  let p = new Array(n).fill(1);
  for (let round = 0; round < 500; round++) {
    const next = p.map((_, i) => {
      let won = 0, against = 0;
      for (let j = 0; j < n; j++) {
        if (i === j) continue;
        won += wins[i][j];
        against += (wins[i][j] + wins[j][i]) / (p[i] + p[j]);
      }
      return against > 0 ? won / against : p[i];
    });
    const mean = Math.exp(next.reduce((sum, value) => sum + Math.log(value), 0) / n);
    const scaled = next.map(value => value / mean);
    const moved = Math.max(...scaled.map((value, i) => Math.abs(value - p[i])));
    p = scaled;
    if (moved < 1e-9) break;
  }
  return Object.fromEntries(players.map((player, i) => [player, p[i]]));
}

/** How often `a` would be picked over `b` at those strengths. */
function chance(a, b) { return a / (a + b); }

if (typeof module !== "undefined") module.exports = { seeded, shuffled, schedule, tally, strengths, chance };

// ---- the page ----

if (typeof document !== "undefined") (function () {
  const data = JSON.parse(document.getElementById("data").textContent);
  const items = new Map(data.items.map(item => [item.id, item]));
  const players = data.players.map(player => player.key);
  const names = Object.fromEntries(data.players.map(player => [player.key, player.name]));
  const KEY = "blind-reading:" + data.set;
  const app = document.getElementById("app");

  marked.use({ gfm: true, breaks: false, renderer: { html(token) { return escape(typeof token === "string" ? token : token.text); } } });

  function escape(text) {
    return String(text).replace(/[&<>"]/g, c => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" }[c]));
  }

  function load() {
    try {
      const saved = JSON.parse(localStorage.getItem(KEY) || "null");
      if (saved && saved.set === data.set && Array.isArray(saved.picks)) return saved;
    } catch (error) { /* a browser that keeps nothing: the reading still works, just not across a reload */ }
    return null;
  }

  function save() {
    try { localStorage.setItem(KEY, JSON.stringify(state)); } catch (error) { /* see load() */ }
    send();
  }

  // What a saved file holds: which reply was picked each time, never the replies.
  function record() {
    return { set: data.set, started: state && state.started, saved: new Date().toISOString(),
             players: data.players, picks: state ? state.picks : [] };
  }

  // A page made to send its picks (`taste.py --send-picks`, served by `serve.py`) sends them to where it
  // came from at each pick, so a reader on a phone has nothing to save or carry back. A page opened from a
  // file sends nothing, and a send that fails is tried again with the next pick: the browser keeps them.
  function send() {
    if (!data.sendsPicks || !/^https?:$/.test(location.protocol)) return;
    try {
      fetch("picks", { method: "POST", headers: { "Content-Type": "application/json" }, body: JSON.stringify(record()), keepalive: true })
        .catch(() => {});
    } catch (error) { /* no fetch here: the file can still be saved by hand */ }
  }

  function fresh() {
    const seed = (Math.random() * 4294967296) >>> 0;
    return { set: data.set, seed, trials: schedule(data.items, players, seed), picks: [], started: new Date().toISOString() };
  }

  let state = load();
  let shownAt = 0;

  function el(tag, attributes, ...children) {
    const node = document.createElement(tag);
    for (const [name, value] of Object.entries(attributes || {})) {
      if (name === "class") node.className = value;
      else if (name === "html") node.innerHTML = value;
      else if (name.startsWith("on")) node.addEventListener(name.slice(2), value);
      else node.setAttribute(name, value);
    }
    for (const child of children) node.append(child);
    return node;
  }

  function start() {
    document.onkeydown = null;
    const done = state ? state.picks.length : 0;
    app.replaceChildren(
      el("h1", {}, "Which reply would you rather have had?"),
      el("p", { class: "lead" }, "Each screen shows something you said and two replies to it. Nothing says where either came from: "
        + "some are from models that can run on the phone, and some are what ChatGPT actually replied. Pick the one you'd rather have had, "
        + "or call them about the same. Skim as you would a real reply."),
      el("p", { class: "lead" }, `There are ${data.items.length}. Stop whenever you like: every pick counts, and your place is kept in this browser. `
        + (data.sendsPicks ? "Your picks, and nothing else, go to the computer this page came from as you make them."
                           : "Nothing leaves this page until you save your picks to a file at the end.")),
      el("div", { class: "start" },
        el("button", { class: "main", onclick: () => { if (!state) { state = fresh(); save(); } trial(); } }, done ? `Carry on (${done} done)` : "Start"),
        ...(done ? [el("button", { onclick: () => { if (confirm("Start over and forget the picks made so far?")) { state = fresh(); save(); trial(); } } }, "Start over"),
                    el("button", { onclick: result }, "See the result so far")] : [])));
  }

  function trial() {
    const now = state.trials[state.picks.length];
    if (!now) return result();
    const item = items.get(now.item);
    const before = (item.before || []).map(turn => el("div", {},
      el("div", { class: "who" }, turn.role === "user" ? "You" : "The reply you got then"),
      turn.role === "user" ? el("div", { class: "said" }, turn.content) : el("div", { class: "md", html: marked.parse(turn.content) })));
    const reply = (side, letter) => el("section", { class: "reply", "aria-label": "Reply " + letter },
      el("p", { class: "name" }, "Reply " + letter),
      el("div", { class: "md", html: marked.parse(item.replies[now[side]] || "") }));
    const pick = choice => () => {
      state.picks.push({ item: now.item, left: now.left, right: now.right, pick: choice, seconds: Math.round((Date.now() - shownAt) / 1000) });
      save();
      trial();
    };
    app.replaceChildren(
      el("div", { class: "count" },
        el("span", {}, `${state.picks.length + 1} of ${state.trials.length}`),
        el("span", {},
          ...(state.picks.length ? [el("button", { class: "quiet", onclick: () => { state.picks.pop(); save(); trial(); } }, "Back one")] : []),
          el("button", { class: "quiet", onclick: result }, "Finish now"))),
      ...(before.length ? [el("details", {}, el("summary", {}, "What came just before"), el("div", { class: "earlier" }, ...before))] : []),
      el("div", { class: "label" }, "You said"),
      el("div", { class: "said" }, item.prompt),
      el("div", { class: "pair" }, reply("left", "A"), reply("right", "B")),
      el("div", { class: "bar" }, el("div", { class: "row" },
        el("button", { class: "main", onclick: pick("left") }, "A"),
        el("button", { onclick: pick("tie") }, "About the same"),
        el("button", { class: "main", onclick: pick("right") }, "B"))));
    document.onkeydown = event => {
      if (event.target.closest && event.target.closest("button, summary, a")) return;
      if (event.key === "a" || event.key === "A" || event.key === "ArrowLeft") pick("left")();
      else if (event.key === "b" || event.key === "B" || event.key === "ArrowRight") pick("right")();
      else if (event.key === "s" || event.key === "S" || event.key === "ArrowDown") pick("tie")();
    };
    shownAt = Date.now();
    window.scrollTo(0, 0);
  }

  function result() {
    document.onkeydown = null;
    const picks = state ? state.picks : [];
    const strength = strengths(picks, players);
    const rows = tally(picks, players).sort((a, b) => strength[b.player] - strength[a.player]);
    const counted = picks.filter(pick => pick.pick !== "skip").length;
    const table = el("table", { class: "result" },
      el("tr", {}, ...["", "Picked", "Same", "Passed over", "Picked over an even opponent"].map(head => el("th", {}, head))),
      ...rows.map(row => el("tr", {},
        el("td", {}, names[row.player] || row.player),
        el("td", {}, String(row.wins)), el("td", {}, String(row.ties)), el("td", {}, String(row.losses)),
        el("td", {}, counted ? Math.round(100 * chance(strength[row.player], 1)) + "%" : "–"))));
    const file = () => {
      const blob = new Blob([JSON.stringify(record(), null, 1)], { type: "application/json" });
      const link = el("a", { href: URL.createObjectURL(blob), download: "blind-reading-picks.json" });
      document.body.append(link); link.click(); link.remove();
    };
    app.replaceChildren(
      el("h1", {}, counted ? "Your picks" : "No picks yet"),
      el("p", { class: "lead" }, `${counted} ${counted === 1 ? "pick" : "picks"} so far` + (state && counted < state.trials.length ? `, of ${state.trials.length}.` : ".")),
      table,
      el("p", { class: "note" }, "The last column is the usual ranking for comparisons like these (Bradley-Terry, as Chatbot Arena uses): how often each "
        + "would be picked over an opponent of average strength, from who was picked over whom. With few picks it moves a lot; "
        + "the saved file lets the spread be worked out properly."),
      el("div", { class: "start" },
        el("button", { class: "main", onclick: file }, "Save my picks to a file"),
        ...(state && state.picks.length < state.trials.length ? [el("button", { onclick: trial }, "Carry on reading")] : [])),
      el("p", { class: "note" }, data.sendsPicks
        ? "Your picks are sent to the computer this page came from as you make them, so there is nothing to save. They hold which reply you picked each time, not the replies themselves."
        : ("The file is named blind-reading-picks.json and goes to your downloads folder. It holds which reply you picked each time, "
          + "not the replies themselves.")));
    window.scrollTo(0, 0);
  }

  start();
})();
