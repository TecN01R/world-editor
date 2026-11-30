# Design review

How a rendered screen is checked (CLAUDE.md, "Workflow"). The specification is docs/design.md; this is the checklist that holds a rendered screen against it. Since 2026-11-29 an install doesn't wait for the renders (Kevin: "faster iterations with fewer needed renders"): they are looked at when they come, for anything a change broke elsewhere, and Kevin is asked for a screenshot when a screen needs seeing.

## How

1. Push. CI renders the scenes in `ci/scenes.txt` on the Duo simulator and publishes them on the `ci-screenshots` branch, with each screen's accessibility tree and what `ci/check_ui.py` found. A push that changes only the app renders the core scenes; the render an install rests on is a full one (every scene): a push that changes the design system or `ci/`, or a run by hand (`gh workflow run ci.yml --ref main`).
2. `ci/fetch_screenshots.sh` copies them into `build/shots/current` and keeps the set before as `build/shots/previous`.
3. Look in this order: `missing.txt` and `checks.txt`; the contact sheets (`sheets/`), where differences between screens show; each screen; the type crops (`crops/`); the large-text shots; then the previous set, for anything that changed and wasn't meant to: `ci/compare_shots.py <reviewed set> <new set>` lists every picture that differs and where, and each one is looked at, not only the screens the change was for.
4. Write each finding as: the scene, the place on it, the rule's number, and how bad (blocker, major, minor). A finding that can't name a rule is dropped or becomes a new rule here first. Sizes and positions come from the accessibility tree, not from the eye.
5. For a change that alters a screen on purpose, a second reviewer who hasn't seen the change repeats step 3.

A picture is only a first pass at motion and behaviour: what a still can't show (a push, a swipe back, a fold) is in the last section.

## Rules

**The same everywhere** (contact sheets)
1. No bar across a leaf, no tab: the box at the foot, the two drawers (all his pages from the left, all his conversations from the right) alike in look, full height, over everything, on a World screen that isn't the front page the line at its head that leads back, and the app's few controls in the Duo's column, where iOS places them. Sheets keep iOS's own bar.
2. One title treatment per kind of screen: the front page's is the world's name; a page's own title is its first line under its head; Talk has none.
3. Content starts at the same left edge on every leaf, text and controls alike, and nothing touches the display's edge, the clock's column, the camera or the fold.
4. The same role looks the same everywhere: a heading, a page's row (name, then one line), a note under a reply, an empty state.
5. One symbol per meaning; outline, one colour.
6. Grey and white only. Red only on a delete. No other hue.

**Each screen**
7. What the leaf is for is the first and largest thing on it. The box is the same on every leaf: +, the field, Send.
8. Nothing clipped, overlapping, or cut off mid-word; nothing under the keyboard; nothing of one leaf showing on the other or under the clock. What scrolls under the box shows through it only softened, and nothing shows beside it; what scrolls up under the line at a screen's head dissolves over a line's height, and at rest nothing there is faded.
9. Every control is at least 44 pt in both directions (inline links aside).
10. Every control has a VoiceOver label; an icon button has a title. A screen with another over it, and everything under Focus mode, is out of the accessibility tree (the tree leaves out what is hidden from VoiceOver, so what is in it can be reached; `ci/check_ui.py` fails a front page found under another screen).
11. An empty screen names what's missing and says how it fills: by talking.
12. His words are in `ink`; the app's small text in `ink2`; nothing under 24 pt in `faint`.

**Reading** (crops and the reported measurements)
13. Line height is what the line's length calls for (docs/design.md, Reading): 1.40 times the type size folded and 1.47 unfolded at the default text size, down to 1.30 on very short lines, as drawn: the check measures the step between baselines in the picture as well as reading the app's own figures, which once said 26.67 pt under lines drawn 24.7 apart.
14. A line holds about 36 to 40 characters in a leaf, folded or unfolded (each leaf's column is about 350 pt), and 60 to 66 where the writing has the whole display, in Focus mode (the median of full lines), never over 68 by that measure; one line of narrow letters may run longer.
15. Ragged right; no stack of three hyphens; no single short word alone on a last line where pushing out could avoid it.
16. Punctuation as print sets it: curly quotes, true dashes, ellipses.
17. Read and Edit agree: the title and kind sit within 1 pt of each other, the writing starts as far under the title, and it is set in the same column, type size and line height (its lines may break at different words where reading shows print's punctuation).
18. His words are New York and the app's are San Francisco, never mixed within one role.

**Large text and contrast**
19. At the accessibility size nothing is clipped; rows wrap instead of truncating; the box still works and still leaves room to read.
20. With Increase Contrast, text brightens and nothing disappears.

**Folded and unfolded**
21. The same two leaves in both: folded shows the one in front, unfolded both, World on the left and Talk on the right. Nothing else differs between them.
22. Unfolded, the leaves meet at the fold, in the middle of the display, neither lying across it; each leaf's column is centred in its leaf.
23. What his words did stands straight under what he said and above the reply, a page at a time, each line with its Undo. Its page's name, tapped, turns World to that page with the sentence marked and in view.

**Against the last set**
24. Nothing changed that wasn't meant to.

## What a still can't show

Checked by hand in the simulator's run or on the phone, and by UI tests as they are added:
- Folded, the column's first button turns between the conversation and the page; in the conversation a swipe right brings the page in and a swipe left pulls the conversations out, following the finger; on the page a swipe right pulls all his pages out and a flick left goes to the conversation; the line at a page's head goes back the way he came, and from the first page opens all his pages.
- The column's buttons follow the leaf in front folded and the drawer when one is out; unfolded they stay the same whichever leaf is touched.
- The drawers: a tap beside either, or a swipe back toward its edge, closes it; a row tapped opens; a row held renames or deletes it; Select in the column, rows tapped, then Delete, deletes them together. No row anywhere answers a swipe.
- Each leaf keeps its place when the other is in front; the app reopens where he left off.
- Unfolded, World turns to the page his words went to as they land, and the page scrolls to them; sending from World, folded, turns to Talk.
- The box finds a page as its name is typed, and choosing it clears a search but leaves a sentence.
- Folding, unfolding and rotating keep the text, the scroll position and the keyboard.
- A reply that is still being written doesn't jump the conversation about.
- Undo takes back exactly what its line says.
