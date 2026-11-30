# To do

The working list for World Editor. Kevin and Claude both edit it. Delete a line once
it's on the phone and checked, or answered; git history keeps what's done.

**No new companion features until Kevin has caught up** (Kevin, 2026-11-27: "all the features are
outgrowing the pace at which I can understand their development"): only fixes to what he reports.
Testing is using it: when a reply is bad or something feels off, he says so, and Claude pulls the
conversation and the phone's log to find out why.

## The design, surfaced from how he works (Kevin, 2026-11-28)
After install 1: "The screenshots don't have me convinced you have an understanding of a radical, new, zero cognitive load, doesn't feel like an app interface." "I feel you did a lot of nothing from what I can see." Then: "I don't know the design I know you need to surface it based on the gigabytes of conversations I've had with both you and ChatGPT in regards to how I work and how this chat first interface should work."
- Done 2026-11-28: every message he has sent on this project (687) and his ChatGPT history (5,739 conversations, 1.6 million of his words) read and measured for how he works; the design that follows is docs/design.md (How he works, Principles, The two leaves, The box, Talk, World). The evidence, with his words, stays in git-ignored private/design-evidence/. The tabbed design is dropped
- [ ] Install 2, the two leaves and the box. On his phone since 2026-11-29 02:02 (078d8cc), not opened yet: rendered five times and reviewed by three pairs of reviewers first; its log to be read once he has used it. No bars, tabs or drawer: Talk on the left, World on the right, one box under them; folded, one leaf at a time, a swipe or the box's last button between them. What he says is read into his pages before the reply and shows straight under his message, in his words, each line with Undo; unfolded, the page it went to turns up beside it. The box finds a page as he types its name. World's front page is a book's contents, what he has lately talked about first. A page has one line at its head that leads back, and is edited by tapping its words; Focus and Done are in the bar over the keyboard; Focus mode is over both leaves. A world has one conversation, the earlier ones above it, and the app opens where he left it
  - his first ten seconds with it: open the app unfolded and say one thing about the world: it lands on the right-hand page in his words before the reply starts
  - to check on the phone, which a still can't show: the sideways swipe between the leaves; tapping his words brings the keyboard there and Done puts the page back where it was; the keyboard handed into Focus mode and out; a row swiped to delete on the front page against the leaves' own swipe; folding and unfolding with the keyboard up
  - reviewed twice on the first full render by two reviewers who hadn't seen the code (2026-11-28: not yet; the calm screens passed, the faults were where the app acts): Connections laid out off its leaf, the download button's word invisible, the @ list crossing the fold, the box and the bar over the keyboard crowding at large text, no title on World's own screens, a name asked for before a world is made. All put right and rendered again
  - reviewed twice again on that render (2026-11-28: not yet, on fewer and smaller things): the @ list squeezed to a strip over the page's title (iOS took the keyboard's height off the room it was given a second time); the front page still VoiceOver's to read under a page (hiding a screen only takes when the screen is a container; the render check now fails on it); a line going under the head of a page looked cut (the fade was too shallow; it is a line deep now and only there once the page has scrolled); a page turned to from what his words did opened at its top with nothing marked (it opens at the sentence, marked); small text in iOS's dim grey in the conversation and Changes; facts at the large text size a screen and a half tall; Connections' lines missing at the large size
  - known and left, from those reviews and my own (none stops him using it):
    - a correction replaces the fact but leaves the sentence it contradicts in the page's writing ("There are nine of them." beside "There are only seven…"). CLAUDE.md has this as a rule (his "a", 2026-11-27); it isn't built. Next, with install 3
    - there is no Stop for a reply being written, and nothing more can be sent until it finishes
    - Changes at the accessibility text size wraps a line back under its icon; the Edit Field sheet opens at half height and sets its kinds faintly
    - Focus mode's paragraph dots are 32 pt wide (to become iOS's own page control, docs/stock-deviations.md)
    - a name that leads to its page is underlined where the page is read, and only his own `@` links are where it's edited: the other underlines go while the keyboard is up
    - with the keyboard up for a page, unfolded, the conversation beside it runs on under the keyboard
    - the companion's replies keep the straight apostrophes the model writes (a reply is shown as written)
    - a field's or a kind's name is shown as typed (a straight apostrophe stays straight); a fact's long value can end on one short word alone (SwiftUI's text has no rule against it)
    - under a reply with several versions, the arrow that can't go further looks like the one that can
    - where a fact is stacked and the page is edited, tapping its name changes its value; the field's own options (rename, remove) are in the kind's menu then
    - at the large text size the arrow back through a reply's versions stands in from the reply's left edge; a preview line or a card's name that doesn't fit is cut by iOS mid-word, with its dots
    - Connections draws a link straight between its two cards, through any card that lies between them, where it can be read as that card's; the Changes sheet's lines are still set by hand (white, where the conversation has the app's grey); with the keyboard up for the box, unfolded, the front page beside it runs on under the keyboard; the top of the conversation has no fade (a line is cut by the display's own edge)
    - when the box grows, the conversation's end doesn't come up with it: a second line typed in the box covers that much of the last message, and at the large text sizes the last of a reply can open behind the box (seen in two unfolded pictures of one render). Two tries at bringing the end up from the app's side each stopped iOS keeping the end in view as the app opens (a reply or "Adding to your pages…" arriving then was left under the box), so both were taken out; it wants a way that doesn't scroll the conversation from the app at launch
    - opening the app on a message of his that has no reply yet: the reply can come before his words are read into his pages (the reply's first ask is dropped for a second one at launch, and the second finds the message already being read and doesn't wait); a new ask should wait for the one it drops to wind up. Sending a message is not affected
    - after Return at the end of a long page, one render caught the editor scrolled past the caret's line, the page's end near the top of the leaf (the three renders before had it right): to watch for on the phone
    - the @ list is placed by two numbers measured on the simulator (what iOS keeps at the display's top and leading edges, 8 pt folded and 21 unfolded); the phone's log now says where iOS really puts it (MENTION lines), to check them against
  - to think about, from how he works (names come last for him; the blank page): a page made by hand could open in Focus mode, in its writing, with no title asked for
- [ ] The layout as he meant it (Kevin, 2026-11-29, of the build on his phone: "God that's a god awful interpretation of what I said I said swipe left and right you can go between your open conversation and your open page. Swipe all the way left it opens a drawer of all your different pages. Swipe all the way right it opens a drawer of all your different conversations. Both can be managed the same way. And it has to LOOK GOOD. Not this half assed halfway under the chat input and then cut off at the top. And these buttons in the sidebar should be aware of the screen you're looking at not always the same!"): the open page left, the open conversation right; a drawer of all pages from the left and of all conversations from the right, alike, full height over everything; the column's buttons by the screen in front (folded, and with a drawer out); unfolded, where the phone can't tell which leaf he's looking at, the column holds both and stays the same: Pages, Conversations, and one More in two parts (his question, 2026-11-29: "if following what I'm looking at is a stupid idea because of the unfolded design"). Rendered three times and reviewed (3c73e80); the renders caught the page's leaf empty in a world with pages, and dark bands across the drawers, both put right. On his phone since 2026-11-29 17:36 (3c73e80), not opened yet. Left: the page chip over the field is 36 pt tall (under a touch target)
  - fixing (Kevin, 2026-11-29: "There's a perceptible delay between a drawer closing and being able to swipe left or right between page and conversation"): a drawer put away kept taking touches while it slid out (5e4cbd8, with the large text cut short in the drawer's rows); on his phone since 2026-11-29 19:37, to feel
  - no row swiped any more (Kevin, 2026-11-29: "We can't have the delete swipe in the menu anymore because it fights the gesture ... Please provide a different delete / quick delete methodology"): rows are held for Rename… and Delete; several at once by Select in the column (a circle before each row, then Delete; pages to Recently Deleted at once, conversations asked once); each drawer swipes closed toward its edge; on Recently Deleted a swipe left goes to the conversation as on any page. Rendering, then installed
  - a fact changed where it's read, as where it's edited (Kevin, 2026-11-29: "It's also not immediately evident how to edit these fields, at least the ones with a link? The page screen looks decent enough now and I like your new mentions at the bottom"): a page's name in a fact opens a menu, Open first, then the names to change it to; a date, a choice, a yes or no its own control at a tap, no longer a detour into Edit with the keyboard in the writing. Rendering with the swipes' change, then installed
  - to check on the phone: each drawer pulled out by a swipe and put away by a tap beside it; a page row in the pages drawer swiped to rename or delete it; the column's buttons changing folded as the leaf turns, and staying put unfolded
- [ ] Install 3, his words without hardening them, and the world he has already talked out: a what-if, a "maybe" or a question about a thing he has a page for stays on that page as something he's still wondering, never as a fact; each page lists the moments in the conversation it was spoken of; his side of his ChatGPT world conversations brought in as the earlier part of the conversation and read into pages (never ChatGPT's words), reviewed before it reaches the phone
- Later, from the same reading: pointing at an item of a reply by tapping it ("is this one true?"); saying a change instead of making it ("call them Organizations"); saying more while a reply is still being written, and stopping one
- For Kevin, when it matters (a rule of his, not a design option): some of what he settles was worked out by the companion and stands only in its words (a calculation, a name). May a passage of a reply he deliberately keeps sit in a page, marked as the companion's and never as his?
- Known limit: a world's one conversation is one file, saved whole at each message; fine for months of talk, to be cut into parts before it grows past that

## The correction (Kevin, 2026-11-27; plan approved)
Kevin, after a day of patch installs: "This is not at all reaching any of the goals of frictionless
use, consistency, or professional development that I desire of this app. Please correct it using the
latest techniques and research." His yardstick: "I can't know I'm using an app it has to be effortless
and just flow"; "the text has to look gorgeous like it was printed but also be easy to read chapter
upon chapter"; "I want to feel like my world is growing itself and I'm uncovering it". What was wrong
underneath: filing waited two minutes and lost whatever was still waiting; "she", "he", "it" and "they"
weren't filed in the world's conversation; screens were swapped rather than pushed; every screen set
its own fonts and spacing; nothing was looked at on a screen before it reached him. Three installs,
each rendered on the Duo simulator and reviewed before it reaches his phone.
- [ ] 0 Groundwork, nothing on the phone. Done 2026-11-28 (kept here until install 2 starts from it): the specification (docs/design.md), the design lint, named sizes, colours and text styles with their contrast measured, a sample world, a scene for each of 39 screens, CI rendering them folded, unfolded and at large text, and checks by measurement, of the screens' elements and of the pictures themselves (ci/check_ui.py: about 400 findings on today's screens once its own false ones were removed, the rebuild's list). The test screens for the Duo's side column, tabs, panes, titles, sheets and folding were rendered the same day and their answers are in docs/design.md (Measured on the Duo); they stay in the debug build until install 2 is built, then go. Still to do in the checks: a typing scene photographed while it was still scrolling (its picture 40 pt off its measurements); one unfolded CI runner in two reading no screen's elements at all, which the check now reports and a re-fold didn't cure
- [ ] 1 Install 1, his words reach his pages and read like print. On his phone since 2026-11-28 14:11, rendered and reviewed twice first; checked on the phone's log that afternoon (no crash; the built-in filing check 5 of 5; the model loaded with its two lanes, 5.64 GB of memory left; a message left over from another conversation read 3 s after opening; a reply's filing done within a second of the reply; writing at 27 to 29 tokens a second, no slower than before), and still to be judged by his use: filed right after every reply ("Adding to your pages…"); nothing lost when the app closes; "she", "he", "it", "they" and "the guild" go to the page just talked about (only ever adding, with Undo); filing in its own lane so replies stay as fast; a page set by the reading rules (line height 1.40 folded and 1.47 unfolded, a line of at most 30 em), its title wrapping and its gaps the same read and edited, field rows 44 pt tall, labels in the brighter grey, a switch in iOS's own colour. Still to read off the log as he uses it: what his own sentences file (so far only questions, which file nothing), and the wait for a reply's first words (9.4 s on the first, which looked his pages up before answering). The renders caught two things before anything was installed: the editor dying on any page with writing, and the page's lines drawn 2 pt closer than the rules set (a baseline offset meant to centre the text in its line, which TextKit takes off the line's height; a second reviewer measured it in the pictures, and the check now measures the pictures too). The second review of the corrected pages then found a dash left alone at the start of a line where speech breaks off (now kept with the word before it) and three hyphens in a row at an accessibility text size (hyphenation is now no freer on short lines; the check counts hyphens in a row)
  - Known and left for install 2 (from the two reviews of the renders): opening Edit scrolls to where the caret was, so the page jumps, and at an accessibility text size that leaves the title cut at the top or off the screen; the editor has an Add Field or Add Type row the read view lacks; unfolded at large text a page's title sits 58 pt higher edited than read; the @ menu's list runs into the keyboard and the format bar; a date's value is a San Francisco pill when edited; the side column has its pinned button above Back; unfolded, the app opens with the drawer over the conversation; the model's Download button is white on white; Connections opens with its canvas off the left edge and a line through a card; the Undo arrows are 15 by 14 pt; with the keyboard up, the conversation's last message sits under the message field; unfolded with the keyboard up, the drawer's button comes and goes; about one paragraph in ten still ends on a single word at the default size (TextKit's push-out doesn't always manage it); in Focus mode the top line meets the camera cut-out, the page dots hang 6 pt off the folded screen and one dot is orange
  - To look at once the lines are right: a line's extra room sits above its text (TextKit's placement), so the caret and a selection reach higher than the letters; whether that needs evening out is judged from the renders and from use
- [ ] 2 Install 2 as planned then, two tabs (dropped 2026-11-28 for the two leaves, above; what was built for it stays under them): done so far, the pages list, its rows, the editor's screen and the world menu moved into files of their own (116 of 122 screens identical, the rest the ones that vary by timing), `Place`, where he is in the app, kept and brought back; and one router owning what the old shell kept in five places, every page opened through it (119 of 122 screens identical). The visible part was to be the tabs and stacks in the old shell's place (on hold: see After install 1), built on docs/design.md's Measured on the Duo (a page's screen without a title band, the page beside the conversation by its share of an always-present split, the router's one marked line dropped so Back retraces), then reviewed twice like install 1. What it will be: Talk and World tabs placed by iOS; real Back, swipe and trail; reopening where he left off; one quiet line of page names under a reply, a page peeked from it (beside the conversation when unfolded); Send becomes Stop; every screen rebuilt from the same parts. The drawer, the hand-made Back buttons and the ⋯ menus go. Then, by him: a minute of folding, unfolding and rotating in each tab
- [ ] 3 Install 3 as planned then (now above): what's new, and the names only mentioned so far, on World's front page
- "Each discrete action has its own undo" (Kevin, 2026-11-24): kept as he said it, an Undo on every line of what his words did
- Never: totals, streaks, progress bars, badges, notifications
- The research behind it is in git-ignored private/reports/; Kevin doesn't choose between design options ("experience will be [the arbiter] and so will research and comparing to other apps")

## What the app is for (Kevin, 2026-11-27)
"Literally this app should enable me to finally write my novel, conceptualize how everything looks by
the art it generates, help me with prompts and refinements, and make it so writing doesn't seem scary
and no brainblocks exist." Order proposed: the world filling itself from talk (now), then art from his
pages (on the phone), then the novel itself (chapters drafted in Focus mode with the world and the
companion at hand). "Refinements", answered: "I want it to help me when I am stuck, not by giving me
ideas, but by coaxing it out of me": questions that draw his own ideas out, never ideas of its own.
The companion runs stock with blank instructions, so this goes in as his own instruction (he tells it
"from now on…", and it adds it to Instructions)

## The conversation first (Kevin, 2026-11-27)
The goal, in his words: "I'll just usually talk with ChatGPT and never actually formalize anything so
as long as it feels like that experience but things are actually created frictionlessly then that's
what I want."
Kevin: "I want to write it conversationally or in any messy way and be able to refine it back and
forth and that populates my pages. I do want them to be structured. And they need to be malleable
enough that everything about them can change and the system is smart enough to adapt." The app is
pages first today; this makes the conversation the place he writes and the pages what comes out of it.
- [ ] 1 The conversation as the home screen: opening a world lands in its conversation, no page or type to pick; the pages a tap away, where he reads his world (editing them by hand stays possible, never needed)
- [ ] 2 New pages from what he says: each person, place or thing he talks about gets a page, in his words, its type and fields taken from what he said; a line under the reply shows what changed, with Undo
- [ ] 3 Changes that stick: a correction replaces the sentence it contradicts, even one he typed (Kevin: "a"), marked, with Undo; renames everywhere; "those two are the same" merges pages
- [ ] 4 Structure that reshapes itself: types and fields appear, rename and merge as the world grows
- [ ] Welcoming, not intimidating, everywhere (Kevin, 2026-11-27: "the pages and any area should look welcoming"; what's wrong is "cold and plain", "maybe it's all the black", no theme wanted): dark mode in iOS's softer grey (Kevin: "Better but color or warmth might be better"), then warm colours after gruvbox (Kevin: "Yes, I used to be partial to gruvbox myself but I don't want to deviate outside what iOS allows"), reverted ("The gruvbox looks half assed": the page a coloured panel inside iOS's grey bars and side column). Dark only (Kevin: "Let's stop offering a light mode I'll never use it"). The pages list as a book's contents (installed). Colour from each world's art: on hold, as it would meet the same edges
- The risk: the phone's model is small, and "smart enough to adapt" rests on it; tried on his own world from step 2

## Try on purpose: a 10-minute walkthrough of the companion
- [ ] 1 Open a page you've written on and ask what it thinks of something on it: it answers without searching first (it's given the open page)
- [ ] 2 Tell it something new about that page ("she trained at the Iron Abbey"): after the reply, your sentence is in the page, highlighted, after your paragraph about the same thing, with Undo under the reply
- [ ] 3 Ask how this page connects to another one: it searches your pages ("Searched your pages" in its thinking)
- [ ] 4 Ask a real-world question ("how did old lighthouses keep the flame lit?"): it looks it up on Wikipedia ("Searched Wikipedia for …" under the reply)
- [ ] 5 + beside the message field → Scan Documents, Choose File or a photo (pictures first ask for a one-time 990 MB download), then ask about it. How well it sees pictures is yours to judge: NVIDIA trained it on words only
- [ ] 6 Say "from now on, keep your replies short": "Added to Instructions: …" shows under the reply

## Tell Claude if anything looks or feels wrong
- [ ] On the phone, nothing to check on purpose (Kevin, 2026-11-27: "Yes" to folding the list); each line's
      details are in git history: faster first words (warm-up), Swift 6, the lifted limits, more memory
      (5.8 GB), Nemotron's replies, fonts (San Francisco for names, New York for values), empty fields
      hidden, margins after the app switcher, the companion's button after unfolding, and the stock-first
      audit's batches 1, 3–8, 10 and 12 (docs/stock-deviations.md)

## Stock-first audit (plan approved 2026-11-24): work left
- [ ] 9 Stock swaps: the menu's title done; left: a stack in the sidebar for conversations and filters, UIPageControl for Focus dots
- [ ] 11 Clean-up: download cancel/expiry and ordered progress done; TRIAL logging stays until the speed and Live Activity tests are read; thinking plumbing kept for search

## A companion for 8 GB+ phones, not just the Duo (Kevin, 2026-11-24; plan approved)
- One model, for every iPhone from the 15 Pro on (≈6 GB app budget, whatever the RAM) and Android phones with 12 GB+; 8 GB Androids get no companion (Kevin, 2026-11-24). Budget: ≤4–4.5 GB of the app's own memory, ≤5–5.5 GB resident with the weights
- [ ] Search again for a faster, stronger model than Nemotron (Kevin, 2026-11-25, after dropping the 26B again): the search found nothing faster AND stronger; Ling-3.0-tiny was tried stock (2026-11-25) and not taken (docs/models.md). The bar (Kevin): faster AND stronger; slower or smaller isn't a win; models run stock, community builds are fine
- [ ] 2 The model: Nemotron 3.5 Bolt E4B chosen (Kevin, 2026-11-25), thinking capped at NVIDIA's 128 tokens, with search_pages. Built in (llama.cpp), bartowski's Q4_K_M file; filing without thinking, which is faster
- [ ] 3 Benchmark mode on the Duo, held to an 8 GB phone's memory
- [ ] 4 iOS: the one model, offered where the phone's memory allows it
- [ ] DFlash, NVIDIA's helper for faster writing (researched 2026-11-26, docs/models.md): waiting for Kevin, after he's tried the warm-up. A trial on the Duo would be about a day's work and 737 MB more to download; kept only if it writes at least 1.5 times faster there
- [ ] Speed floor (Kevin, 2026-11-24): about reading speed once it starts writing, ~6 tokens/s, on the weakest phone (the iPhone 15 Pro); no saved cache ("I'm not taking more space"), so reading the prompt has to be fast too. Nemotron on the Duo, first reply (2026-11-25): writes 23 tokens/s, reads 1,400 tokens/s, first words 7.4 s with the load (3.3 s); memory 3.1 GB left to the app. The 15 Pro is still to measure
- [ ] Android app: later, its own native project

## Companion
- [ ] His ChatGPT conversations into his world (proposed 2026-11-27; the export arrived that day, kept in git-ignored private/; next after the correction): file his own side of them (never ChatGPT's words) into pages as the companion files a message, each with Undo, so he starts with the world he has already talked out
- [ ] Pick the model that best reproduces his ChatGPT on the phone (Kevin, 2026-11-27: "now that we have all the data from my ChatGPT we should pick the model that best reproduces those results and that user experience on device"). The comparison is done (2026-11-28; `eval/`, results in docs/models.md): seven stock models over 261 of his world-building turns, scored against what ChatGPT replied, no AI judge. Nothing is clearly closer to ChatGPT than Nemotron, the model on his phone; Qwen3.5-4B and Ling-3.0-tiny are level with it, and Ling writes three times as fast
  - [ ] His blind reading decides (Kevin, 2026-11-28: "On my phone"): 20 screens, something he said and two replies with no names (four models and ChatGPT's own); he picks one or calls them the same, stops when he likes. Served from this computer on the home Wi-Fi; the link is in the conversation. Then: rank his picks (`eval/taste/picks.py`), and measure the one he prefers on the phone against Nemotron (the bar: faster and stronger)
  - [ ] Whichever model wins, the conversation has to show what such replies contain (headings, lists, tables): replies are shown as inline Markdown today
  - The suite stays as the companion's test suite (Kevin, 2026-11-25: "an open standard or way to properly set up a test suite for our own app and the way our app is meant to be used"). The export holds no custom instructions or memories
- [ ] Search: built on Nemotron (search_pages, thinking capped); check it finds things on the phone
- [ ] A statement run into a question in one sentence ("Old Tamsin is 71 not 61, does that change anything?") isn't filed: the whole sentence counts as a question, so nothing of it is read (found building the filing check, 2026-11-28; a few in a hundred of his messages are shaped so). Read the statement before the comma
- [ ] A conversation too long to read whole is cut to its newest 24,000 characters (`Companion.ask`). Measured 2026-11-28: filling the context instead changed nothing in the replies and made the first word a third slower, so the cut stays. What is left: the cut moves at every message once a conversation is that long, so the model reads all 24,000 again each time (seconds on the phone); with one conversation a world, cut in steps so what it has read stays read
- [ ] The early part of a long conversation: once a conversation outgrows what the model reads at once, its older turns are neither read nor searchable (search covers his pages and his other conversations, not the one it's in). Long-running conversations are how he works (2026-11-27, from his ChatGPT history), so the turns that no longer fit should be searchable too
- [ ] Filing through tools (make page, set field, rename, set page text), each with Undo
- [ ] Live Activity: does tapping it reach the app? If never, our own Live Activity

## Later
- [ ] Image generation on the phone (Kevin, 2026-11-25): one model that does tools and images, or a separate image model to download; research running
- [ ] Remove the old full prompt (CompanionPrompt's instructions, examples, background) once the stock one has settled; unused by the app until then
- [ ] Spotlight finds every world's pages
- [ ] Replies keep running in the background (Kevin, 2026-11-26: "absolutely yes"): built (`BackgroundReply`). The Duo offers the GPU to a background task, but Apple gives the Background GPU Access capability only to paid Apple Developer Program teams: it refused the free team ("does not have a program membership that is eligible for this feature"). Waiting on Kevin: join the program ($99 a year; signing then also lasts a year instead of 7 days), or leave it
- [ ] Download keeps its speed when the app isn't in front
- [ ] The whole web, beyond Wikipedia, needs a search provider and key
- [ ] VoiceOver pass over the page title and fields
- [ ] Paragraph IDs drifting when paragraphs are edited (`reconcile`)
- [ ] World calendar date picker
- [ ] Reproducible replies ("same reply" pin)
- [ ] Does the companion speak first on pages too?

## Waiting on Kevin
- [ ] The AI charter and CLAUDE.md name protections from code the app never runs (fact extractor,
      knowledge base, model catalogue's checksum rule, creative-request and illustration guards):
      remove that code and reword the charter to what actually guards it, or keep it?
- [ ] Done in Focus mode: keep, or let Exit Focus also close the keyboard?
