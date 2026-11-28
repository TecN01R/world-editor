// Drives the built page as a reader would, in jsdom: start, pick through every screen, result, saved file;
// and checks what it sends: its picks, for a page made with --send-picks, and otherwise nothing.
//     node page-test.js PAGE.html      (jsdom beside it, `npm install --prefix eval/taste jsdom`, or on NODE_PATH)
const assert = require("node:assert");
const fs = require("node:fs");
const { JSDOM } = require("jsdom");
const html = fs.readFileSync(process.argv[2], "utf8");
const dom = new JSDOM(html, { runScripts: "dangerously", url: "https://example.invalid/page.html", pretendToBeVisual: true });
const { window } = dom;
const { document } = window;
window.scrollTo = () => {};
let saved = null;
window.URL.createObjectURL = blob => { saved = blob; return "blob:made-up"; };
window.HTMLAnchorElement.prototype.click = function () {};
const text = () => document.getElementById("app").textContent;
const made = JSON.parse(document.getElementById("data").textContent);
const names = made.players.map(player => player.name);
// What the page sends anywhere: only its picks, and only a page made to send them.
const sent = [];
window.fetch = (where, request) => { sent.push({ where, method: request.method, record: JSON.parse(request.body) }); return Promise.resolve({ ok: true }); };
const named = () => names.filter(name => text().includes(name));
const button = label => [...document.querySelectorAll("button")].find(b => b.textContent.trim() === label);

assert.match(text(), /Which reply would you rather have had\?/);
button("Start").click();
const total = Number(/1 of (\d+)/.exec(text())[1]);
assert.ok(total >= 3);
let seen = 0;
for (let i = 0; i < total; i++) {
  assert.match(text(), new RegExp(`${i + 1} of ${total}`));
  assert.match(text(), /You said/);
  assert.equal(document.querySelectorAll(".reply").length, 2);
  assert.deepEqual(named(), [], "no names while reading");
  assert.equal(document.querySelectorAll("script:not([id]):not([type])").length, 2, "a reply's own <script> was not let into the page");
  if (document.querySelector(".md table")) seen++;
  // the exchange before is there to open (a conversation's first message has none)
  assert.ok(document.querySelector("details .earlier") || made.items.some(item => !item.before.length));
  if (i === 1) {   // Back one returns to the screen before
    button("Back one").click();
    assert.match(text(), /1 of /);
    button("A").click();
  }
  button(["A", "About the same", "B"][i % 3]).click();
}
assert.match(text(), /Your picks/);
assert.deepEqual(named(), names, "every name in the result");
assert.ok(seen > 0, "a table was rendered from Markdown at least once");
button("Save my picks to a file").click();
assert.ok(saved, "a file was offered");
const stored = JSON.parse(window.localStorage.getItem(Object.keys(window.localStorage)[0]));
assert.equal(stored.picks.length, total);
if (made.sendsPicks) {
  assert.ok(sent.length >= total, "its picks were sent as they were made");
  assert.ok(sent.every(one => one.where === "picks" && one.method === "POST"), "to where the page came from, and nowhere else");
  const last = sent[sent.length - 1].record;
  assert.equal(last.picks.length, total);
  assert.deepEqual(Object.keys(last).sort(), ["picks", "players", "saved", "set", "started"], "which reply was picked, never the replies");
  assert.ok(!JSON.stringify(last).includes("made-up message"), "none of the reading's text is sent");
  assert.match(text(), /sent to the computer this page came from/);
} else {
  assert.equal(sent.length, 0, "a page not made to send its picks sends nothing");
}
console.log(`page ok: ${total} screens read, result shown, picks kept (${stored.picks.map(p => p.pick[0]).join("")})` + (made.sendsPicks ? ", picks sent" : ""));
