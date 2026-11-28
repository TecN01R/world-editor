const assert = require("node:assert");
const { schedule, tally, strengths, chance } = require("./app.js");
const players = ["reference", "m1", "m2", "m3"];
const items = Array.from({ length: 60 }, (_, i) => ({ id: "item-" + i, replies: Object.fromEntries(players.map(p => [p, p + " says " + i])) }));
delete items[3].replies.m3;                       // one model didn't reply to one item
const trials = schedule(items, players, 12345);
assert.equal(trials.length, 60);
assert.deepEqual(schedule(items, players, 12345), trials, "the same seed gives the same order");
assert.notDeepEqual(schedule(items, players, 54321), trials);
const pairCount = {}, left = {};
for (const t of trials) {
  const key = [t.left, t.right].sort().join("+");
  pairCount[key] = (pairCount[key] || 0) + 1;
  left[t.left] = (left[t.left] || 0) + 1;
  const item = items.find(i => i.id === t.item);
  assert.ok(item.replies[t.left] != null && item.replies[t.right] != null, "both replies exist");
  assert.notEqual(t.left, t.right);
}
assert.equal(Object.keys(pairCount).length, 6);
assert.ok(Math.max(...Object.values(pairCount)) - Math.min(...Object.values(pairCount)) <= 1, JSON.stringify(pairCount));
// A reader who always prefers reference > m1 > m2 > m3, calling m2 and m3 the same.
const rank = { reference: 3, m1: 2, m2: 1, m3: 1 };
const picks = trials.map(t => ({ ...t, pick: rank[t.left] === rank[t.right] ? "tie" : rank[t.left] > rank[t.right] ? "left" : "right" }));
const s = strengths(picks, players);
assert.ok(s.reference > s.m1 && s.m1 > s.m2 && Math.abs(s.m2 - s.m3) / s.m2 < 0.35, JSON.stringify(s));
const rows = tally(picks, players);
assert.equal(rows.reduce((n, r) => n + r.wins, 0), rows.reduce((n, r) => n + r.losses, 0));
assert.equal(rows.find(r => r.player === "reference").losses, 0);
assert.ok(chance(s.reference, 1) > 0.9 && chance(s.m3, 1) < 0.3);
// No picks: everyone even.
const even = strengths([], players);
assert.ok(Object.values(even).every(v => Math.abs(v - 1) < 1e-6));
// Skips count for nothing.
assert.deepEqual(strengths(picks.concat([{ item: "x", left: "m1", right: "m2", pick: "skip" }]), players), s);
console.log("logic ok:", JSON.stringify(pairCount), "left sides", JSON.stringify(left), "strengths", Object.entries(s).map(([k, v]) => k + " " + v.toFixed(2)).join(", "));
