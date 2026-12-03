# Design specification

This is what every screen is built from and checked against. It comes first: a screen is specified here, built from the shared parts, rendered on the Duo simulator, reviewed (docs/design-review.md), and only then installed.

Kevin:
- 2026-11-27: "when I use this thing I can't know I'm using an app it has to be effortless and just flow without me thinking about it. Everything at my fingertips when I need it exactly when I want it."
- 2026-11-27: "text has to be consistent, button placement, the text has to look gorgeous like it was printed but also be easy to read chapter upon chapter of text with ease."
- 2026-11-27: "I want to feel like my world is growing itself and I'm uncovering it."
- 2026-11-27: "I'll just usually talk with ChatGPT and never actually formalize anything so as long as it feels like that experience but things are actually created frictionlessly then that's what I want."
- 2026-11-28, of the tabbed design that stood here before: "The screenshots don't have me convinced you have an understanding of a radical, new, zero cognitive load, doesn't feel like an app interface." And: "I don't know the design I know you need to surface it based on the gigabytes of conversations I've had with both you and ChatGPT in regards to how I work and how this chat first interface should work."

So the design below is derived, not chosen from options: from everything he has said about this app (687 messages), and from how he has actually used a chat for two years (his ChatGPT history: 5,739 conversations, read and measured on 2026-11-28; the evidence, with his words, is in git-ignored `private/design-evidence/`). Each decision names what it rests on. One design ships and is adjusted from what he reports after using it.

**How it's enforced**
- The numbers live in `Packages/WriterKit/Sources/DesignTokens` (tested on Linux: contrast, scales, reading rules).
- The app's fonts, colours and shared parts live in `App/Sources/DesignSystem/` (its components in `Components/`). Nothing outside it sets a font, colour, spacing, duration, bar or symbol, not the shell (`Shell/`), the features (`Features/`) or the companion's code (`AI/`): `ci/lint_design.sh` fails the push. Only the debug scenes (`Debug/`) are left out. Nothing is painted to imitate depth (shadows, gradients, blurs); the shell and the features log nothing; the design system holds no app state; no file is over 400 lines. Files not yet moved over are listed in `ci/design-lint-baseline.txt`, and files over the length in `ci/length-baseline.txt`; both lists only shrink.
- Every screen has a scene (`-scene <name>`, `ci/scenes.txt`) rendered folded, unfolded and at large text on every push that touches the app.

**What's built** (update as work lands)

| Part | State |
|---|---|
| Lint and its baseline | built: 14 files still to move onto the design system |
| Tokens, text roles, reading type | built for the page, read and edited (`Ink`, `Role`, `ReadingType`, `PageTitleView`) |
| Scenes and the render checks | built: 42 scenes (`ci/scenes.txt`), measured by `ci/check_ui.py` |
| Filing after every reply, nothing lost, "she" and "the guild" to the page just talked about | built (install 1) |
| The two leaves and the box; the world answering first; the front page; a page's head; editing by tapping; Focus over both leaves | built 2026-11-28, rendered; in review (install 2) |
| Where he is, kept and restored (`Place`, `Router`) | built |
| The shell as Claude's and ChatGPT's (The shell): sidebar, Pages, Connections, a page beside the conversation, a page's own conversation | specified 2026-11-30; install C |
| What he's still wondering, and where he said it, on each page; what he has already said elsewhere brought in | install 3 |

## How he works

What the record shows, as far as it shapes the design.

1. **A fragment is a whole message.** A dozen words, one thought, often a statement run into a question, unpunctuated, said mid-thought with no background; he points with "it", "that one", "the second". He expects to be understood.
2. **He has never been able to write on the page, and has always been able to talk.** The blank page and the form both stop him; the chat box never has. What he works out in conversation stays there and is never written up.
3. **He keeps the ideas and the words his own.** He turns down nearly every offer to write or invent for him. He uses a companion to check his ideas against the real world, to hear them back, and to remember.
4. **Most of what he says about his world is not yet settled:** a what-if, a doubt, a question with a fact inside it. He wants it to stay loose ("malleable"), and what he does settle he says plainly, often as "ok so…". Facts drift and get corrected over months.
5. **What chat fails him on is memory.** His world forgotten, mixed with another, or told back wrongly is what ends a conversation, and words put in his mouth are his sharpest complaint. The first thing he asks a new companion is what it knows about his world.
6. **He comes back and carries straight on,** after an hour or after weeks, without a recap. He manages nothing: no folders, no archive, no titles.
7. **He finds things by typing a few letters or by being offered them,** not by browsing a hierarchy. He would rather type than drag.
8. **Being asked stops him.** A question from the app, a field to fill, a choice to make, a name to give first: each is a reason to close it.
9. **He reads for pleasure** (a good wiki, print) and wants his own world to read that way; he likes finding a world out piece by piece.
10. **He wants it clean, flat and its own:** few controls, sharp lines, type doing the work; nothing that looks like every other app, and nothing that advertises its AI.

## Principles

1. **It works as the apps he already uses do.** The shell is the Claude and ChatGPT apps', in stock iOS and Liquid Glass: a sidebar of conversations, a conversation with its field at the foot, his pages as a gallery of cards, a page opened beside the chat (Kevin, 2026-11-30: "Completely stock, Liquid Glass … Essentially a blatant ripoff of a design already pioneered by Claude and ChatGPT but written for a frictionless writer"). Nothing to learn. (How he works 1, 2, 7, 10.)
2. **Nothing but his words and iOS's own furniture.** No bar, button or panel of the app's own drawing: what isn't his words is a stock control. (How he works 10. Kevin, 2026-11-27: "I can't know I'm using an app".)
3. **The world answers first.** When he says something about his world, the first thing that happens, before the reply, is his own words taking their place in it, where he can see them: the companion puts them there itself, unasked, as Claude and ChatGPT act with their tools (Kevin, 2026-12-03: "it needs tools for creating its own based on our conversations...that's like, the whole point of this app"). (How he works 2. Kevin, 2026-11-27: "into words that I can view"; 2026-11-28: "a lot of nothing from what I can see".)
4. **Only his words, as he said them.** A page is made of his sentences, never reworded, each leading back to the moment he said it. What he said plainly becomes a fact; what he only wondered stays a wondering. Nothing hardens: a newer word takes an older one's place, and the older is kept. (How he works 3, 4, 5; docs/ai-charter.md.)
5. **Nothing asks him anything.** No title, kind, field, choice or confirmation, before he writes or after. Structure is only ever something he finds already made, and changes by saying so. (How he works 8. Kevin, 2026-11-24: "extreme structure and form without me having to".)
6. **A new conversation each time, the old ones a tap away.** The app opens in a new conversation (Kevin, 2026-12-01: "always start me on a new conversation when I launch the app"; before, the one he was last in). His conversations are the sidebar's list, to go back to another, or rename or delete one; whatever is said in any of them goes into the same pages, so the world remembers the same in all. (How he works 6 and 8. Kevin, 2026-11-29: "the ability to start a new one or manage the other ones".)
7. **His world reads like a book.** His words in one serif face on one measure, set as print sets them; names lead to their pages. Unfolded, a page opens beside the conversation, as Claude opens an artifact beside its chat. (How he works 9. Kevin, 2026-11-23: "one half of the screen… right next to the page"; 2026-11-27: "looks nice on the Duo which already reads like a book".)
8. **What it did is there to see and to undo,** where it happened. (Kevin, 2026-11-24: "each discrete action it takes has its own undo". Apple's generative-AI guidance; Microsoft's Guidelines for Human-AI Interaction 9 and 11.)
9. **The same everywhere, and nothing to look after.** One of each thing, in one place; no settings to tune, no modes to choose, no upkeep.
10. **Under the surface it is an iPhone:** iOS's own scrolling, text editing, menus, sheets, Dynamic Type and VoiceOver. What's left out is the furniture, not the behaviour.

## The shell

(Kevin, 2026-11-30, with pictures of the Claude and ChatGPT apps on his Duo: "This is how I'm imagining the new UI. Completely stock, Liquid Glass, a sidebar that shows all the conversations, and it also opens to fill the screen when folded. The pages are like artifacts, cards that can later show the art but presently just have to show a preview of each of the page contents. They're just a section in the header of the sidebar and opening the Pages shows all the pages just as artifacts does. Each page can have its own conversation but it's a single conversation that can be reset but not multiple conversations. And that page only has context on that page. While conversing in the main conversations clicking a linked page or mentioned page in the chat opens a sidebar page like the artifact view in Claude." And: "Connections could be its own similar space although it's currently a neglected view." This replaces the two leaves, the box over them and the sliding drawers of 2026-11-28 to 11-30.)

- **A split view** (`NavigationSplitView`): the sidebar, and beside it what's open. Unfolded, the sidebar has iOS's own width beside the rest; folded, iOS makes it one stack and the sidebar fills the display, as Claude's does. The app opens in the conversation he was last in, with the sidebar a Back away.
- **The sidebar**, as Claude's: the world's name as its title, which is the menu of worlds (switch, New World, Rename, Delete); iOS's search field, as Notes and Mail have it, finding pages and conversations; two rows, **Pages** and **Connections**; then his **conversations**, the one he was last in first, each by the name he gave it or else his first words. A conversation is renamed or deleted from its menu (held) or by swiping it (what it put into his pages stays); Select chooses several. **New Conversation** is the compose button: folded, at the sidebar's top, under the clock; unfolded, beside the search at the sidebar's foot, as Messages has it (Kevin, 2026-12-01: "I'll take the new conversation button next to the search when unfolded").
- **A conversation** (Talk, below) fills what's open, with its field at the foot.
- **Pages**, as Claude's Artifacts and ChatGPT's Space: tabs across the top, All and one for each kind; then every page as a card, its name, its kind, and the first lines of his writing on it (the picture of it, once there are pictures). New Page is its +. A card opens its page. **Recently Deleted** is a row of the sidebar's, under Connections, while anything is in it, as Notes and Photos list theirs (Kevin, 2026-11-30, having deleted a page by mistake: "shouldn't this screen have a recently deleted section or side bar button"); it opens over Pages.
- **Connections** is its own place, as Pages is: the web of his pages and the links between them.
- **A page opened from the conversation** (a name under his message, a name in a reply) opens beside it, as Claude opens an artifact: unfolded, a column at the trailing side, iOS laying out the sidebar and the conversation around it (the app hid the sidebar as it opened, and the split view then showed the column again on its own, empty: Kevin's screenshots, 2026-12-01); folded, over the whole display, with Close, Edit and Find in Page in the side column, as Claude's artifact takes the display folded (Kevin, 2026-11-30, of the sheet it was first: "sheet chrome still not visible and lacking margins. Here's how an artifact opens in Claude, consuming the screen with buttons like close on the side"; then, of it pushed as a plain page for a time: "Tapping on links in the conversation no longer opens the page like Artifacts in Claude"). One page at a time, as Claude's panel shows one artifact. It's a preview: a name followed in it (in the writing, a fact, Mentioned In) opens that page full, with the conversation one Back behind it, as a link tapped in iOS's previews opens the real thing; the page that was only looked at isn't a step to go back through (Kevin, 2026-12-01: "Should we disable any links or mentions clicks in the preview view? There's no back navigation here"; then "it should go back to the conversation when I hit back not the entry from the preview I never maximized / edited"). Edit opens the page itself in the conversation's place, the keyboard at the end of its writing, as VoiceOver's Edit on a page does (Kevin, 2026-12-01: "Lets replace that maximize button with an edit button"): folded the preview already fills the display, so what opening it adds is writing in it. Close puts it away. Unfolded it's iOS's inspector on the split view itself, with a bar of its own across its top (Close, Edit, Find in Page), as Claude's artifact panel has; an inspector on a screen inside the split view, even closed, took that screen's bar buttons (Kevin, 2026-11-30: "Where are any of the buttons for this chat??? Unfolded???"). On Kevin's phone iOS showed this inspector by itself, empty, at launch and on a new conversation, with the app's state saying it was closed (2026-12-01: "what is this blank area here"; 12-02: "Useless screen on the side", and, of the app's own half-and-half tried in its place for an afternoon, "use iOS's panels bro just don't call them at funny times"); CI's simulator never showed it. From 2026-12-02 to 12-03 the app hid the inspector itself whenever it saw it with no page beside (`InspectorWatch`); that hid a page he had just opened, as he came back to the app, behind iOS's back, and nothing he tapped brought it back (Kevin, 2026-12-03: "no matter what I click nothing brings back the side sheet", then "No workarounds please"). It's gone: the inspector is iOS's, shown and closed only through its binding, and an empty one, if it comes back, is traced from his screenshot. It never has a stack with a path of its own: one in the split view's column crashed SwiftUI whenever a page or conversation opened.
- **Each page has a conversation of its own**, one, opened from the page's speech bubble, and laid out as Claude's chat and artifact are, side by side, with what he came for in front, on the left (Kevin, 2026-12-02: "The primary content should always be on the left or full width when unfolded; so a conversation opening a preview is on the left whereas on the page the page is primary and the conversation is the sheet"): unfolded, the page stays where it is and its conversation opens beside it, in iOS's inspector, with Close, Find and Reset Conversation across its top (at the inspector's foot Find lay over the field's Send); folded, the conversation alone, pushed over the page, Back returning to it. Folding and unfolding turn the one into the other. A name followed in the page, or Back from it, leaves its conversation. (Until 2026-12-02 it was the other way round, the conversation in front and the page beside it: Kevin, 2026-11-30, "Ideally the chat in the page looks like the artifact view in a chat of Claude".) In it the companion sees that page and nothing else, and what he says there goes into that page only. New Conversation in its menu clears it (what it put into the page stays).
- **Search:** stock, on the screens that list things, the sidebar (pages and conversations) and Pages: a plain iOS search, which iOS places and shapes, button or field, for each width, folded and unfolded; the sidebar's, unfolded, is said to be the sidebar's (iOS's `.sidebar` placement), so its field stays in the sidebar: left to the automatic placement iOS made it the window's search, across the foot of everything left of the page beside, and it ran out from under the sidebar slid over it (Kevin, 2026-12-01: "Is the search extending off the sidebar normal?", "You're kidding me that this is stock iOS 27 search behavior on the Duo") (Kevin, 2026-12-01: "As always follow stock for the search", "I thought it was define 1 configuration and iOS handled everything"; from 2026-11-30, "Can we make it a rule search should always be on the bottom on every page it's available on", the app held it to the bottom bar as a button, and unfolded, where the sidebar is a column with no bar at its foot, it was nowhere: "Shouldn't search be here or always visible?"). Find in Page is at a page's foot too, in its trailing corner, read or beside a conversation (Kevin, 2026-12-01: "Can we put search back in the bottom corner"), and not while he types, when the page's bar is Back, Focus and Done. Find in Conversation is at its foot's trailing corner too, beside the message field, a button of its own (Kevin, 2026-12-01: "Search can't be at the bottom here?"; it was in the bar beside Back for a morning, and on 2026-11-30 iOS's search field at a conversation's foot rose over the keyboard into the bar's other buttons). Both open iOS's own find bar. `ci/lint_design.sh` fails a search the app places or shapes itself.
- Everything he moves with is iOS's: its bars, Back, toolbar buttons, menus, sheets, search fields, in Liquid Glass. Folding and unfolding change only widths, but for a conversation's screen, made again: folded it carries the full-screen page opened from it.
- **Back** is iOS's, retracing the screens he came through; held, it lists them by name (each page's, each conversation's) to go straight to one. A page or conversation already behind him is gone back to, never stacked a second time (Kevin, 2026-12-01: "I could be like 40 nested and I could see it be annoying").
- **A new conversation each time:** the app opens in a new conversation, at launch and when a world is switched to; where he was (the page open, the one beside it, the trail) isn't kept (Kevin, 2026-12-01: "remove any logic that remembers what page I was last on and always start me on a new conversation when I launch the app"). His earlier conversations are in the sidebar.

## The field

One row at the foot of a conversation. It never moves, and it is never covered: the keyboard lifts it.

| Part | What it does |
|---|---|
| **+** | a menu of what it can see or read: Photo Library, Take Photo, Scan Documents, Choose File |
| **the field** | what he says: New York, growing to six lines, then scrolling. Its placeholder is the app's only instruction: "Say or ask anything" |
| **Send** | white once there's something to send; plain, with a faint arrow, until then and while a reply is still being written (he can type, and send when it has finished) |

- **It is there before the companion is:** while its model is still to download, he can type, and Send waits.
- At the accessibility text sizes the field's text goes on growing and the two round buttons stop at a quarter over a touch target, as a bar's buttons do (held, they show large); the placeholder is then "Say anything".
- **While he edits a page's own writing** the keyboard is the page's: the field steps aside for the bar of Bold, Italic and lists over the keyboard, and nothing else, as Notes' bar over its keyboard, and like Notes' one capsule across the width, its buttons spread evenly along it (Kevin's screenshot of Notes, 2026-12-01: "Notes format bar"). Focus and Done are in iOS's bar (on the Duo folded, its side column), Done as iOS's confirm button, as Notes' checkmark while a note is typed in, and while he types they're all it holds besides Back: the page's other buttons come back when he's done (with them too, the column above the keyboard had room for none, and iOS folded them all, Done with them, into one menu: Kevin's screenshot, 2026-12-01, "I mean there's A LOT in here") (Kevin, 2026-12-01, asked how he'd reorganize them: "Yes"; before, 2026-11-23, they were at the keyboard bar's end: "the focus button should move either into the same bar as the formatting OR in its own button in line and next to it"). With the keyboard in the title or a fact there's no bar over it.
- Every part is a stock control with a VoiceOver label.
- **The page open beside the conversation goes with what he says** (Kevin, 2026-11-29: "The conversation isn't context aware based on the page I'm on?"): the companion is told which page is open beside it and reads it whole with his message, as it read the open page when each page had a conversation of its own; and "this", "she", "it" in what he says are read into that page first. Which page that is shows over the field, as the files going with a message do and as VS Code shows the file a question is about (Kevin, 2026-11-29): an eye and the page's name. Tapped, it is left out of what he says next, the eye struck through, until another page is in view.

## Talk

- The conversation in one column, oldest first, opened at its end. A quiet line of the date where a day begins.
- **What he said:** on the right, raised, in New York.
- **What his words did:** straight under what he said, at the left, before the reply. One entry for each page his words went to: the page's name, then his sentence as it now stands there, or the fact as a name and its value (a corrected value shows the old one struck through beside the new). A rule down its left edge, no fill. Tapping the page's name opens that page beside the conversation, at the sentence, which is marked there; each has its own Undo. While his words are being read: "Adding to your pages…". When nothing came of them, nothing shows.
- **What the companion said:** at the left, plain, San Francisco, with its Markdown shown (headings, lists, tables), written as it comes. Under it, quietly: what it looked up, and what it added to his instructions. While it thinks, "Thinking…" can be opened to read the thought, and "Thought" after (Kevin, 2026-11-24: "That was cool being able to see that"); the arrow that opens it stands beside the word, as quiet as the note.
- **A reply tried again** (hold it: Try Again) keeps each try: "‹ 2 of 3 ›" under it turns between them, and the one showing when he answers is the one the conversation goes on from (Kevin, 2026-11-24).
- A reply never moves what he's reading: sending brings the conversation to its end, and the reply grows below.
- An empty world shows one line over the field, at the margin: "Talk about your world. What you say becomes its pages." Pages says "No Pages Yet", and that they are made from what he says.

**The order of things after he sends.** The companion begins its reply, and when what he said tells something about his world, or something he told it isn't in his pages, it first calls its `add_to_pages` tool (docs/companion.md): what he has said in the conversation that isn't in his pages yet is read into them, in his words, on the model's second lane; what went in shows under each message it came from ("Adding to your pages…" while it's read), and the reply follows, knowing what it put in. A message it didn't put in, a question included, is read after the reply, so nothing waits on his asking. (Principle 3. On the Duo a statement is read in a second or two (the phone's log, 2026-12-02 and 03); from 2026-11-28 to 2026-12-03 the app read it before asking for the reply, and the companion, not knowing, offered to make the pages it had already made or claimed ones it hadn't.)

## Pages and a page

**Pages** is the world at a glance (The shell): the tabs, All and each kind, the kind most lately added to first; the cards, the page most lately added to first (by his own writing on it, or by words of his that went into it from the conversation). A dot stands by a page that has grown since he last opened it. A card held has Rename… and Delete…; deleting a page, from its card or its menu, asks first in iOS's alert, saying it stays in Recently Deleted for 30 days (Kevin, 2026-11-30: "Deleting a page should require a confirmation"); a kind's tab held has the kind's options (its fields, its name, deleting it).

**A page** is read as a wiki's entry is:
- iOS's own Back leads the way he came, when he came from another page;
- its title; its kind (the line is kept, empty, on a page of no kind, so every page has one rhythm); its facts as names and values (empty ones are not shown). A fact whose name and value don't fit side by side (a long value, or large text) is one block: its name's line with its value close under it, the block as a whole the touch target; where the page is edited the block is the value's own control;
- his writing, set by the reading rules, names leading to their pages;
- where other pages mention it.
- **Mentioned In**, the pages that name it, each with the sentence that does, at the foot of the page: under the writing when it's long, at the bottom of the screen when it's short (Kevin, 2026-12-01: "can mentions always be bottom aligned?").
- Its bar, each its own button (Kevin, 2026-11-30, of them in a More menu: "Unnecessary number of buttons collapsed into the ... menu"): its conversation (a speech bubble) alone under Back, then History and Delete Page together in one island (Kevin, 2026-12-01, of Delete alone in a More menu: "Delete is still a menu item? Why?"; of them apart: "The history and the trash should be part of the same island"), Delete asking first, in iOS's dialog grown from the button, and the page kept in Recently Deleted for 30 days (it was in a menu for a day: Kevin, 2026-11-30, "can we hide delete in a menu it's dangerous to keep it here as a main option", before it asked); and Find in Page at the foot's trailing corner. No Edit button: a tap on the page edits it where he tapped, as Notes does, and VoiceOver has Edit as the page's action (Kevin, 2026-11-30: "Does edit need to be its own button? Can't we enter edit mode if we tap something otherwise it shows the read mode?"). Beside a conversation it's only read, nothing on it changed by a tap, with Close, Edit and Find in Page and nothing else (Kevin, 2026-12-01: "no editing should be available in this view, it should be read only. No history. Just expand which actually brings you to the page to edit, and search (for now)"; then "Lets replace that maximize button with an edit button"): Edit opens the page itself with the keyboard at the end of its writing, and its history and conversation are there (Kevin, 2026-11-30: "I don't need a chat page that pops up to have its own chat btw the expansion should just bring you to the full real page and from there you can chat").
- **History** is the page's timeline, newest first (Kevin, 2026-11-30: "a history of every substantial edit with the timeline and the author of the edit"): each edit with when, who made it (he did, or the companion, from which conversation) and what it changed: its name, a fact from one value to another, his writing added, taken out or rewritten. His own are one entry each time he finishes editing, and only past a typo put right (`PageHistory`); the companion's each time it puts his words in. A conversation's Changes stays, for what that conversation did.
- Tapping his writing, the title or a fact edits it there, the caret where he tapped: the same page with the keyboard up, nothing moved. Done, or the keyboard going away, ends it. A new page opens ready to write on, the keyboard in its title.
- A fact is changed the same way read and edited, by tapping its value, in iOS's own control for it: a typed one takes the keyboard there, a date iOS's date button, a yes-or-no iOS's switch, a page's name iOS's menu, with Open first, then the names to change it to and New… (Kevin, 2026-11-29: "It's also not immediately evident how to edit these fields, at least the ones with a link"; 2026-11-30: "should go back to stock Liquid Glass as should everything else that's custom"). A name in his writing is opened straight away.
- Words placed from what he said are marked. Where the page is read, only the ones he has just come for: those his last message put there, or those of the message whose line he tapped in the conversation; and the page opens with them in view, a third of the way down. Where it's edited, every placed word is marked.
- Typing `@` in the writing lists the pages to link, in iOS's own popover with its arrow at the caret (Kevin, 2026-11-22): as wide as the column, under the caret's line or over it where there's more room, clear of the bar over the keyboard; a page's kind beside its name.
- A name tapped opens its page in the same place, pushed, so Back retraces the trail.

**Connections** opens with the whole web in view: where that makes its cards smaller than a touch target they are a picture, and a tap or a pinch brings a place to full size, where a card opens its page. (Neglected; its own step later.) **Recently Deleted** opens from the sidebar, over Pages. New World asks nothing: it makes "My World" (or the next such name free) and opens it; he renames it from the same menu.

## What his words do

- **Automatic, with Undo, and never an approval.** (Kevin, 2026-11-26: "fill in the description based on things I said automatically".)
- **Verbatim.** His sentence goes in as he said it, tidied in capitals and punctuation only (docs/ai-charter.md). Nothing the companion wrote goes into a page.
- **Plain statements become facts** as well: a field and its value, in his words. A later statement that corrects one replaces it ("actually it's a bireme"), and the earlier value is kept in the page's changes.
- **A guess only adds.** "She" or "the guild" sent to the page just talked about fills an empty field or places its sentence; it never replaces or renames.
- **Install 3: what he is still wondering stays with its page,** in his words: a what-if, a "maybe", a question about a thing he has a page for is kept on that page under what he has settled, never as a fact. And **each page lists the moments in the conversation it was spoken of,** each leading back there. (How he works 4, 5.)
- Status lines say what is happening in plain words: "Adding to your pages…", "Searched Wikipedia for …".
- No totals, streaks, progress bars, badges or notifications.

## The few controls

| Where | Control |
|---|---|
| The sidebar | the world's name (its menu); search; Pages, Connections; a conversation held or swiped: Rename…, Delete; Select; New Conversation |
| A conversation's bar | Back; More, each button its own island (Kevin, 2026-12-01: "Can't they be discrete islands per function"); Find in Conversation at the foot's trailing corner ("Search can't be at the bottom here?"); More: Look Things Up, Changes, Instructions…, Share Conversation. No New Conversation, which is the sidebar's (Kevin, 2026-12-01: "I don't want or need a new conversation button from within an existing one") |
| Pages | the kinds' tabs (held: the kind's options); +: New Page; More: the chosen kind's options; a card held: Rename…, Delete… |
| A page | Back; its conversation, an island of its own; History and Delete Page (asking first) together in one; Find in Page at the foot's trailing corner; beside a conversation, only read: Close, Edit, and Find in Page at the foot; his words themselves (tap to edit; names to follow) |
| A page's conversation | Unfolded, beside its page: Close; folded, over it: Back. Reset Conversation, asking first in iOS's dialog grown from the button ("and reset conversation in a pages"; "Can't this be one of those dynamic Liquid Glass button dialogs"); Find in Conversation at the foot's trailing corner; no More |
| Editing a page | Bold, Italic, lists in the bar over the keyboard (while the writing has it); Back, Focus (while the writing has the keyboard) and Done in the page's bar, and nothing else until he's done. The kind's line is a menu: the page's type, Add Field, the type's fields |
| Focus mode | Exit Focus and Done, in iOS's bar (on the Duo, its side column under the clock, as every screen's buttons are), shown on entering and on a tap, then going (docs/focus-mode.md) |
| What his words did | Undo |
| A reply | held: Copy, Try Again; tried again: ‹ 2 of 3 › under it. Its thought, what it looked up and what it added to his instructions open from their lines |
| Sheets (Changes, Instructions, pickers) | iOS's own bar: Close, or Cancel and Done |

### Measured on the Duo

What iOS itself does, from test screens rendered on the simulator (iOS 27.2, 2026-11-28; the screens are gone with the tabbed design they were made for), and from the first renders of the two leaves:

- **The displays:** folded 466 by 678 pt, compact across; unfolded 951 by 669 pt, regular across. With a bar, the side column takes 84 pt at the trailing edge and the bottom 34 pt is kept clear; the content area is then 382 pt across folded and 867 unfolded.
- **The keyboard, folded,** comes up to 374 pt from the top with its row of predictions.
- **Hiding the bars** takes their band away and the content moves up by it: Focus mode gives that room back.
- **A sheet at half height** is a card across the foot of the folded display, and a centred card about 480 pt wide unfolded; with the vertical bar turned off it has its own bar across its top.
- **Folding:** screens with text, a trail, the focus and the keyboard, folded and unfolded twenty times and turned on its side and back four: no crash, and nothing made again.
- **With no bar at all** iOS still keeps its column at the trailing edge (84 pt: the clock, the ring with the Wi-Fi symbol, the camera when the keyboard is up), and nothing at the top: the content area is 382 by 678 pt folded and 867 by 669 unfolded, less 34 pt at the foot. A scroll view draws past its sides into the column unless it is cut there.
- **The fold** is the middle of the display, 475.5 pt, which is not the middle of the content area: the leaves meet on it when World has the display's left half and Talk the 391.5 pt left beside the column.
- **A search field declared with no navigation container** is put by iOS in a bar of its own across the foot of the display.
- **Inside the glass of a bar over the keyboard**, a template symbol is recoloured for the glass, light on dark, whatever colour it was given: a dark tick on a white shape vanished, and showed only with Increase Contrast on.

**Sheets:** Close when changes apply at once; Cancel and Done when there's something to save. Browsing sheets open at half height and pull up; editing sheets are full height.

**Undo** is one button everywhere, an icon labelled Undo, with a 44 pt target.

## Liquid Glass, and nothing else

The app speaks iOS 26's design language and no other (Kevin, 2026-11-29: "Either our own theme and language entirely ... or just stick with Liquid Glass. It's an either or"; of the drawers, a Material Design panel with a shadow and a dark scrim, and fades painted under the box and the heads: "Disgusting please correct"). Two layers: **his content** (his writing, pages and their cards, the conversation, Connections' cards) on the plain background, and **what he moves with** (the field and its buttons, the bars and their buttons, Back, the sidebar, menus, sheets) in Liquid Glass floating over it. Nothing is painted to imitate either: no hand-drawn shadows, glows, scrims or fades. What scrolls under glass is softened by iOS's own scroll edge effect, which a bar attached to a screen (`safeAreaBar`) brings with it. Where the app still draws a control of its own (Focus mode's paragraph dots, until they are iOS's page control), it is the next to go.

## Colour

iOS's own, all of it (Kevin, 2026-11-30: "Get rid of any of my rules please, and make all colors and widgets related to navigation and page layout stock"; before, grey and white only, every control white, dark only). The app names colours for what they're for (`Ink`) and each is iOS's: its accent for controls and what's new, its label colours for words, its separators, its system backgrounds, its red to delete. It follows the phone's Light or Dark setting and Increase Contrast. Links are iOS's, in the accent. No tint or background on bars: iOS draws its own.

## Type

His words are New York wherever they show; the app's own words are San Francisco. New York is set about 1.12 times the size of the San Francisco beside it, so the two look one size. Everything scales with Dynamic Type; nothing is capped.

| Role | Font, size/line | For |
|---|---|---|
| `words.title` | New York Bold 30/36 | a page's title, read or edited |
| `words.body` | New York Regular 19, line by the reading rules | a page's writing; his messages |
| `words.name` | New York Semibold 19/24 | a page's name in a row or card |
| `words.value` | New York Regular 17/22 | a field's value |
| `words.line` | New York Regular 17/22, `ink2` | a preview line or a quote under a name |
| `words.chip` | New York Regular 15/20 | a page's name among the app's small text: in a note under a reply, under a change in Changes, at a screen's head, a page the box found |
| `ui.title` | San Francisco Bold 28/34 | the title of one of World's own screens: Connections, Recently Deleted |
| `ui.body` | San Francisco 17/22, `ink2` | the app's own sentences: an empty screen's, a waiting state's, the line where a reply failed. Never in `ink`, so they aren't taken for his words or the companion's |
| `ui.reply` | San Francisco 17/24 | the companion's replies |
| `ui.heading` | San Francisco Semibold 17/22, `ink2` | a heading in scrolling content, Title Case |
| `ui.label` | San Francisco 15/20, `ink2` | a field's name, a page's kind, a date |
| `ui.note` | San Francisco 13/18, `ink2` | notes under replies: what was filed, looked up, thought |

- List headers, menus, alerts and bar titles are iOS's own.
- **A question before something he chose to do** (delete, undo, start over, a download) is iOS's action sheet, never an alert, as Apple's guidelines have it: an alert is for what he didn't expect, an error or a problem (Kevin, 2026-12-02: "Ok please do the preferred design everywhere"). It grows out of the button that asked it, in its glass (Delete Page, Reset Conversation, Undo in Changes); asked from a menu with no row (Delete World, a kind's Delete), from the screen. A row's swipe or held menu: a card's Delete asks too, out of the card, though it goes into Recently Deleted (Kevin, 2026-12-03: "I always prefer a confirm"); a conversation's Delete and Recently Deleted's Delete Now, which can't be got back, ask at once in the action sheet out of the row itself, as Apple's examples ask from a swipe; the swipe's red Delete isn't the destructive kind, which takes the row away with the question (Kevin, 2026-12-03: "use the newest toolkit please just get me modern dialogs"). SwiftUI closes the swipe as its button is tapped, so the row doesn't stay swiped open as Messages' does (UIKit's list, tried and dropped the same day). Alerts are left for what went wrong and for typing a name (New Type, Rename); in those, the button that does it (Rename, Create) is the alert's main action, filled with the accent as Apple's own alerts draw theirs (Kevin, 2026-12-03, asked whether to: "Yes sure").
- No upper case, no letter-spacing, no other sizes.
- Icons are SF Symbols, outline, one colour, one symbol per meaning (`Symbols`).

## Reading

The page, read or edited, and the conversation share one column.

- **Column:** the width less a 20 pt margin each side, at most 30 em of the body size (570 pt at the default size; 33 em measured 70 characters a line): about 36 to 40 characters a line in a leaf, folded or unfolded (a leaf's column is about 350 pt either way), and 60 to 66 where the writing has the whole unfolded display, in Focus mode.
- **Line height by line length** (a longer line needs more room to find the next one): 1.30 times the type size on lines up to 12 em, 1.40 from 16 to 24 em (folded), 1.47 from 28 em (unfolded), easing in a straight line between, so larger text never sets shorter lines. Set as an exact line height on a whole pixel, never as a multiple of the font's own. A line's extra room sits above its text, where TextKit puts it; no baseline offset raises the text into the middle, since TextKit 2 takes an offset off the line's height (measured 2026-11-28: lines 24.67 pt apart under a 26.67 pt style).
- **Hyphenation** only where a line would otherwise be left well short: a factor of 0.6 up to 24 em, easing to 0.4 from 28 em. Not freer on short lines: TextKit has no limit on hyphens in a row, and 0.9 set three lines running with one at an accessibility size. Ragged right; a lone last word pushed out where possible.
- **Between paragraphs** half a line of type (0.5 em); list items a quarter, half after the last.
- **Punctuation** shown as print sets it (`Typeset`: curly quotes, true dashes, ellipses; a dash is held to the word before it, across a space too, so a line never begins with one). What he typed is kept as typed.
- **The page, top to bottom:** 8 above the title; 8 to its kind; 16 to its facts (each row at least 44 tall, a touch target, its name and value centred on it, with nothing between rows; columns 16); 24 to the writing; 32 before a heading in the content and 12 after; 32 at the bottom. Read and Edit use the same numbers, and the title wraps in both.
- Focus mode keeps its own layout (docs/focus-mode.md).

## Space, shape and motion

- **Space:** 4, 8, 12, 16, 20, 24, 32. The side margin is 20; between rows 12; between sections 32.
- **Corners:** 12 for a chip, 16 for a card, 20 for a bubble; a shape inside another follows its curve. Little is rounded: what his words did is marked by a rule, not a card.
- **Touch targets:** at least 44 pt.
- **Motion:** 0.2 s for a small change, 0.3 s for a larger one, 0.6 s (after 0.3 s) for something arriving, such as his sentence landing in a page. With Reduce Motion, a fade. What follows the finger settles on the 0.3 s spring without bounce, starting at the finger's speed (`Settle`), never from a standstill.

## Shared parts

| Part | What it is |
|---|---|
| `AppShell`, `Sidebar` | the split view, the page beside it and Focus over it; the sidebar |
| `Box` | the field: +, the field, Send |
| `PagesSpace`, `PageCard` | Pages: its tabs and its cards |
| `.sheetScaffold` | a sheet's bar and height, for browsing or for editing |
| `PageTitle`, `ReadingType` | a page's title; his writing set by the reading rules |
| `inFactRow`, `FactBlock` | a fact's name and value side by side in a row, or stacked as one block where they don't fit |
| `Landing`, `DayLine` | what his words did (a page's name, his sentence or the fact, Undo, a rule at its left); the line where a day begins in the conversation |
| `EmptyState` | what's missing and how it fills: by talking |
| `UndoButton` | Undo |
| `Symbols` | one symbol a meaning |

Still set by hand, to move here: the message bubble and reply text, the notes under a reply (and the thought that opens from one), the cards of Connections, the lines of the Changes sheet.

Stock buttons, lists, menus, alerts and sheets are used as they are, never wrapped.

## Names

- A note is a **page**; projects are **worlds**; the app's places are the **sidebar**, a **conversation**, **Pages** and **Connections**, and each page has a conversation of its own; a page is read, or in **Edit** or **Focus** mode.
- An untitled page is "Untitled" everywhere (`Document.displayName`).
- Empty states name what's missing ("No Pages Yet") and say how it fills.

## Accessibility

Dynamic Type on all text; a VoiceOver label on every control; stock controls over custom ones; 44 pt targets; Reduce Motion and Increase Contrast honoured. The render checks fail a control without a label or a target under 44 pt.

## Sources

- Kevin's own words about this app, and his two years of chat history, read and measured on 2026-11-28 (git-ignored `private/design-evidence/`).
- Apple: Human Interface Guidelines, "Designing for iPhone Duo", "Launching", "Generative AI"; the Liquid Glass guidance; the iOS 27.1 SDK's own documentation comments.
- Nielsen Norman Group on hidden navigation; Microsoft's Guidelines for Human-AI Interaction.
- Reading research on line length and leading; the APCA contrast method.
- The research report for this app is in git-ignored `private/reports/`.
