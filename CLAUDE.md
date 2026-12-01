# Working on World Editor

Target: iPhone Duo only, native Swift/SwiftUI with TextKit. No cross-platform
UI frameworks. Fedora is only the xtool build machine.

**The goal is frictionless.** It's for people like Kevin, with a head full of
ideas and a fear of blank pages and of structure, to get it onto the page.
Every feature, and the AI above all, is judged by whether it lowers that
friction: no forms to fill first, no prompts to answer, no setup before
writing. Structure grows out of the writing, never ahead of it.

## Workflow for every change

The to-do list is `docs/todo.md`: work from it, keep it current, and delete an item
only once it's on Kevin's phone and checked, or he has answered it.

1. Make the change. Keep `Packages/WriterKit` Foundation-only (it is tested on Linux).
2. **Simplify before committing:** run the `code-simplifier` agent on the files
   you changed. If that agent isn't available in the session, do the same pass
   by hand: remove dead code and leftovers from experiments, merge duplicated
   logic, tighten names, keep comments accurate. Never change behaviour in
   this pass.
3. Add or update tests in `Packages/WriterKit/Tests` for logic changes.
4. Run the tests (`swift test --package-path Packages/WriterKit`) and the design lint
   (`ci/lint_design.sh`), then push to `main`. CI runs both on Linux on every push; check
   they passed before starting the next change.
5. **Fast iterations, few renders** (Kevin, 2026-11-29: "faster iterations with fewer
   needed renders please. If you need a render ask me and I'll give you a screenshot").
   Install as soon as a change builds, tests pass and the design lint is clean
   (`scripts/run-on-phone.sh --no-launch`, which runs the design lint itself); don't wait
   for CI's renders. To see a screen, ask Kevin for a screenshot of it, naming the screen.
   CI still renders the
   scenes (`ci/scenes.txt`) on every push that touches the app (the repo is public, so
   they cost nothing): look at them when they're there, for something a change may have
   broken elsewhere, but never hold an install for them. (Before this, 2026-11-27 to
   11-29, every screen change waited for a reviewed render, often three rounds.)
   The simulator build uses Apple's model:
   llama.cpp's framework, the companion's engine, has no simulator build. Screenshots
   live only on the `ci-screenshots` branch: CI force-pushes the latest set there as a
   single orphan commit (never on `main`). They are Claude's check: don't send them to
   Kevin unless he asks. A change no screen shows (the companion's engine) is checked by
   its tests and the phone's log instead.
6. Few, complete installs: an install is a finished step Kevin can use, not a patch for
   what he just pointed at. When he reports something, trace its cause in the code and
   the phone's log before changing anything.

## Conventions

- The design has a specification, `docs/design.md`, and it comes first: a screen is
  specified there, then built only from the design system (`App/Sources/DesignSystem/`, with
  its numbers in WriterKit's `DesignTokens`). Nothing outside it sets a font, colour,
  spacing, duration, bar or symbol of its own; `ci/lint_design.sh` fails the push.
- iOS's own colours (Kevin, 2026-11-30: "Get rid of any of my rules please, and make all
  colors and widgets related to navigation and page layout stock"): iOS's accent, text
  colours and backgrounds, following the phone's Light or Dark setting; no look of the
  app's own. No themes. Kevin doesn't choose between design options: decide from research
  and successful apps, ship one, adjust.
- Completely stock (Kevin, 2026-11-30, with pictures of the Claude and ChatGPT apps:
  "Completely stock, Liquid Glass, a sidebar that shows all the conversations ...
  Essentially a blatant ripoff of a design already pioneered by Claude and ChatGPT but
  written for a frictionless writer"; this reverses 2026-11-29's "doesn't even have to
  be stock"). The shell is iOS's own split view, bars, menus, sheets and search, as
  `docs/design.md` (The shell) sets out. A bug is traced, never hidden by swapping a
  component. What's still the app's own (the reading type, Focus mode, the format bar)
  is listed in `docs/stock-deviations.md` with why; a new one gets a line there and is
  named to Kevin when it ships.
- Search is stock: a plain iOS search, which iOS places and shapes (button or field) for each
  width; the sidebar's, unfolded, is said to be the sidebar's (iOS's `.sidebar` placement), so its
  field stays in the sidebar (Kevin, 2026-12-01: "As always follow stock for the search", "I
  thought it was define 1 configuration and iOS handled everything"; before, 2026-11-30, the app
  held it to the bottom bar, and unfolded it was nowhere). Find in Page is at a page's foot, in its trailing corner
  (Kevin, 2026-12-01: "Can we put search back in the bottom corner"); Find in Conversation is a
  button in its bar, beside Back ("Make it search as the other action"), since the conversation's
  foot is its message field. Both open iOS's find bar. `docs/design.md` (The shell), enforced by the
  design lint.
- Accessibility is not optional: Dynamic Type for all text (Focus mode
  sizes itself to the page), VoiceOver labels on every control, standard
  controls over custom ones.
- Type: what the user writes is New York (their writing, page titles,
  world, field values), wherever it's shown; all other UI is San Francisco,
  including type and field names, which are the app's labels (Kevin,
  2026-11-24). System-drawn text (menus, alerts, iOS's own
  navigation titles, as the unfolded pages list's) keeps the system font:
  iOS ignores the app's fonts there.
- Naming: a note is a **page**; projects are **worlds**; the app's places are the
  **sidebar**, a **conversation**, **Pages** and **Connections**, and each page has a
  conversation of its own; a page is read, or in **Edit** or **Focus** mode.
- Push straight to `main`. Don't create branches: this environment can't
  delete them, so they pile up.

## Rules that are not negotiable

- The AI never authors content. It never rewrites the user's writing; it may put
  their own words from the conversation into a page, tidied only in capitalisation
  and punctuation, marked as placed, with Undo (Kevin, 2026-11-24: "I actually fully
  desire it to fill my pages as long as it uses my own words"). When the user corrects
  something in the conversation, their new words replace the sentence they contradict,
  even one the user typed, marked as changed, with Undo bringing the old one back
  (Kevin, 2026-11-27: "a"). See
  `docs/ai-charter.md`; enforcement lives in `Provenance` and `Guardrails`.
- All inference on device. Never use server-backed Foundation Models.
- Focus mode never scrolls; the last line stays clear of the keyboard. See
  `docs/focus-mode.md`.
