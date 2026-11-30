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

1. **One box.** At the foot of every screen, the same everywhere. It is how he talks, how he finds, and how he goes anywhere. (How he works 1, 2, 7. Kevin, 2026-11-24: "companion always at the bottom", "I like search at the very bottom at all times".)
2. **Nothing but his words and the box.** No bars, tabs, drawers, lists of rows, badges or dialogs. Everything he can press is in the box or is one of his own words. (How he works 10. Kevin, 2026-11-27: "I can't know I'm using an app".)
3. **The world answers first.** When he says something about his world, the first thing that happens, before the reply, is his own words taking their place in it, where he can see them. (How he works 2. Kevin, 2026-11-27: "into words that I can view"; 2026-11-28: "a lot of nothing from what I can see".)
4. **Only his words, as he said them.** A page is made of his sentences, never reworded, each leading back to the moment he said it. What he said plainly becomes a fact; what he only wondered stays a wondering. Nothing hardens: a newer word takes an older one's place, and the older is kept. (How he works 3, 4, 5; docs/ai-charter.md.)
5. **Nothing asks him anything.** No title, kind, field, choice or confirmation, before he writes or after. Structure is only ever something he finds already made, and changes by saying so. (How he works 8. Kevin, 2026-11-24: "extreme structure and form without me having to".)
6. **He is always where he left it, and a new conversation is one swipe away.** The app opens in the conversation he was last in. His conversations are a drawer over it, to start a new one, go back to another, or rename or delete one; whatever is said in any of them goes into the same pages, so the world remembers the same in all. (How he works 6 and 8. Kevin, 2026-11-27: "start on a new conversation or where I last left off"; 2026-11-29: "the ability to start a new one or manage the other ones".)
7. **His world reads like a book.** His words in one serif face on one measure, set as print sets them; names lead to their pages. Unfolded, the Duo is that book open: his pages on the left, the conversation on the right, as VS Code, ChatGPT and Claude set their lists and their chat (Kevin, 2026-11-29: "I'd actually prefer conversation on the right page on the left"). (How he works 9. Kevin, 2026-11-23: "one half of the screen… right next to the page"; 2026-11-27: "looks nice on the Duo which already reads like a book".)
8. **What it did is there to see and to undo,** where it happened. (Kevin, 2026-11-24: "each discrete action it takes has its own undo". Apple's generative-AI guidance; Microsoft's Guidelines for Human-AI Interaction 9 and 11.)
9. **The same everywhere, and nothing to look after.** One of each thing, in one place; no settings to tune, no modes to choose, no upkeep.
10. **Under the surface it is an iPhone:** iOS's own scrolling, text editing, menus, sheets, Dynamic Type and VoiceOver. What's left out is the furniture, not the behaviour.

## The two leaves

The whole app is two leaves and the box under them.

- **The page**, on the left: the page he has open (the one his words last went to, until he opens another). Its head line leads back the way he came; the first page of a trail has none, as there is nothing before it, and all his pages are a swipe right or the column's button away.
- **The conversation**, on the right: the conversation he has open.
- **Two drawers, managed the same way** (Kevin, 2026-11-29: "swipe left and right you can go between your open conversation and your open page. Swipe all the way left it opens a drawer of all your different pages. Swipe all the way right it opens a drawer of all your different conversations. Both can be managed the same way"): all his pages from the left, all his conversations from the right. Each is revealed by the content sliding aside (Kevin, 2026-11-29: "the content sort of shrinks down and the menus reveal themselves", with a picture of a scale-down drawer; 2026-11-30, after it had shrunk to 82% and to 85%: "no margin at the top or the bottom, no zoom out, just the outer curve ok? So it looks like the curve of the duo screen"): the leaves and the box together, as they are, from the display's top to its foot, slide right to show all his pages on the ground at the left, or left to show his conversations at the right, following the finger while pulled. Nothing about the content changes but where it is and its corners, which take the curve of the display's own (read from iOS, `DisplayShape`), so it reads as the screen itself moved aside. The curve grows as the content leaves and is gone as it arrives, in the same spring, as iOS rounds a screen stepping back for a sheet; at rest it is square, rounded by the display itself (Kevin, 2026-11-30: "the removal of the curve should be part of the animation, not a snap at the end"). A drawer coming out ends typing: the box's field and a page in Edit let go of the keyboard (Kevin, 2026-11-30: "the input should not remain selected and the keyboard should collapse when the sidebar opens"). A swipe that begins on a drawer's row only moves the drawer: it never opens the row (Kevin, 2026-11-30: "when I'm closing the drawer it almost always switches conversations or opens new pages which should never happen"). It stops at the menu's edge, its far side running off the display (Kevin, 2026-11-30: "the far edge away from the drawer should continue off screen"). Unfolded, a menu is as wide as iOS's own sidebar, the first column of a split view on an iPad, 320 pt (Kevin, 2026-11-30, of his pages at 390 pt: "Please make the sidebar only take as much as a native sidebar would take"): the leaf beside it is whole, the other running off the display past it. Folded, where iOS has no sidebar, the menu is as narrow as its title allows (236 pt: "Conversations" is 189 pt in `ui.title`, with its margins), and 38% of the leaf stays in view. A tap on the content, or a swipe back, brings it home ("it has to LOOK GOOD"). Each has a title, what it makes (New Page, New Conversation) and then its list; a row tapped opens it, held it's renamed or deleted; Select, in the column, chooses several to delete together. The pages drawer also has the world's name (its menu of worlds), Connections and Recently Deleted, and its pages under their kinds.
- **Folded** (466 pt across) one leaf shows at a time. Swipe right on the conversation for the page; swipe right on the page for all his pages; swipe left on the page for the conversation; swipe left on the conversation for all his conversations. A drawer goes with a tap beside it, or a swipe back toward its edge. Every swipe moves what it moves under the finger, the other leaf as much as a drawer, and when let go goes on to where it would have come to rest, at the finger's speed: a flick goes, a half-hearted drag comes back, as iOS's own paging does. A swipe is sideways if it starts more across than down, and stays sideways as it drifts. While it moves anything, what scrolls under it holds still, as under iOS's own paging. With words of a page selected, a swipe moves nothing, so dragging over them to select more never moves the page; on Connections, which pans under the finger, only a flick brings his pages out.
- **Unfolded** (951 pt across) both show, meeting at the fold: World has the display's left half, Talk what is left beside the clock's column, with the box under it. World then follows the conversation: the page his words last went to turns up beside them as they land.
- **Unfolded and turned upright** is too narrow for two (334 pt each): one leaf at a time, as folded. Two leaves need a display 900 pt across.
- Folding and unfolding change only how wide a leaf is. Nothing is made again: his place in the conversation, the text he's typing, the keyboard and the page all stay. (Apple, Designing for iPhone Duo: "Avoid extreme layout changes as people fold the device".)
- **Where he left off:** the leaf in front and World's trail are kept per world and restored before the first frame (`Place`). Editing and Focus mode are not restored.
- No bar across the screen, no tab bar or drawer. iOS keeps a column at the trailing edge in every pose (84 pt, where the clock is), and puts a bar's buttons there, one under another from under the clock: the app's few controls that aren't his words stand there, placed by iOS (Kevin, 2026-11-29: "The UI also makes horrible use of the side area on the Duo"):
  what stands there follows what he's looking at (Kevin, 2026-11-29: "these buttons in the sidebar should be aware of the screen you're looking at not always the same"). Unfolded, with both leaves in view, the phone can't tell which he is looking at, and buttons that changed with the leaf last touched would change beside the conversation for a tap on the page; there the column holds both and stays the same:
  - the conversation: (folded) the page; the conversations; More: New Conversation, Look Things Up, Changes, Instructions…, Share Conversation;
  - the page: (folded) the conversation; the pages; More: New Page, Connections, Recently Deleted, Delete Page;
  - unfolded: the pages; the conversations; More, in two parts: the page's and the conversation's;
  - the pages drawer: New Page, Connections, Recently Deleted, doing what the drawer's own rows do (a new trail); the conversations drawer: New Conversation.
  Hidden in Focus mode, as every bar is. While a page is typed in, folded, the keyboard leaves room for three; there are three.
- Where one leaf shows, the other is out of VoiceOver's way too; the column's first button turns to it.
- **His conversations** (the drawer from the right), revealed as the content slides left. New Conversation first; then his conversations, the one he was last in first, the one in front marked, each by the name he gave it or else his first words, with when it was last added to. Tapped, a conversation opens; held, it's renamed or deleted (what it put into his pages stays). A tap on the card beside it, or a swipe back to the right, closes it. While it's out, it is all VoiceOver reads, and VoiceOver's own gesture for going back closes it.
- **No row is swiped** (Kevin, 2026-11-29: "We can't have the delete swipe in the menu anymore because it fights the gesture"): a sideways swipe only ever turns the leaves or moves a drawer. Anything in a list (a page or a conversation in its drawer, a page in Recently Deleted) is held for its actions (Rename…, Delete; Recover, Delete Now), as in ChatGPT's and Claude's drawers. Several at once: Select, in the column while a drawer is out, puts a circle before each row; rows tapped are chosen, and the column's Delete deletes them (pages to Recently Deleted at once; conversations, which can't be taken back, once he says so), Done leaves it. Delete is iOS's red, the look's one colour.

## The box

One row at the foot of the display, over both leaves when folded and under Talk when unfolded. It never moves, and it is never covered: the keyboard lifts it.

| Part | What it does |
|---|---|
| **+** | a menu of what it can see or read: Photo Library, Take Photo, Scan Documents, Choose File |
| **the field** | what he says: New York, growing to six lines, then scrolling. Its placeholder is the app's only instruction: "Say or ask anything" |
| **Send** | white once there's something to send; plain, with a faint arrow, until then and while a reply is still being written (he can type, and send when it has finished). The leaves turn in the column, so the box keeps one shape |

- **It finds as he types.** Pages whose names begin with what he is typing, or have a name within them that does ("Tamsin" in "Old Tamsin"), stand in a row over the field, as many as fit, best first; so do those the last word of a sentence finds, once it is three letters long. A name tapped turns World to that page. Little words ("the", "of") and ordinary words inside a long title find nothing. If the field held only the search, it's cleared; a sentence he was writing is left alone. (How he works 7.)
- **It is there before the companion is:** while its model is still to download, the box finds as ever, and Send waits.
- At the accessibility text sizes the field's text goes on growing and the two round buttons stop at a quarter over a touch target, as a bar's buttons do (held, they show large); the placeholder is then "Say anything".
- What scrolls under the box fades out before it reaches the field; unfolded, where World has no box, the same fade stands at its foot.
- **Sending from World** turns to Talk, where his message and what came of it show. Unfolded, nothing turns: both are in view.
- **While he edits a page's own writing** the keyboard is the page's: the box steps aside for the bar of Bold, Italic and lists, with Focus and Done at its end. (Kevin, 2026-11-23: "the focus button should move either into the same bar as the formatting OR in its own button in line and next to it".)
- Every part is a stock control with a VoiceOver label.
- **The page in front of World goes with what he says** (Kevin, 2026-11-29: "The conversation isn't context aware based on the page I'm on?"): the companion is told which page is open beside the conversation and reads it whole with his message, as it read the open page when each page had a conversation of its own; and "this", "she", "it" in what he says are read into that page first. Which page that is shows over the field, as the files going with a message do and as VS Code shows the file a question is about (Kevin, 2026-11-29): an eye and the page's name. Tapped, it is left out of what he says next, the eye struck through, until another page is in view.

## Talk

- The conversation in one column, oldest first, opened at its end. A quiet line of the date where a day begins.
- **What he said:** on the right, raised, in New York.
- **What his words did:** straight under what he said, at the left, before the reply. One entry for each page his words went to: the page's name, then his sentence as it now stands there, or the fact as a name and its value (a corrected value shows the old one struck through beside the new). A rule down its left edge, no fill. Tapping the page's name turns World to that page, opened at the sentence, which is marked there; each has its own Undo. While his words are being read: "Adding to your pages…". When nothing came of them, nothing shows.
- **What the companion said:** at the left, plain, San Francisco, with its Markdown shown (headings, lists, tables), written as it comes. Under it, quietly: what it looked up, and what it added to his instructions. While it thinks, "Thinking…" can be opened to read the thought, and "Thought" after (Kevin, 2026-11-24: "That was cool being able to see that"); the arrow that opens it stands beside the word, as quiet as the note.
- **A reply tried again** (hold it: Try Again) keeps each try: "‹ 2 of 3 ›" under it turns between them, and the one showing when he answers is the one the conversation goes on from (Kevin, 2026-11-24).
- A reply never moves what he's reading: sending brings the conversation to its end, and the reply grows below.
- An empty world shows one line over the field, at the margin: "Talk about your world. What you say becomes its pages." Its front page says "No Pages Yet", and that they are made from what he says.

**The order of things after he sends.** If what he said states anything (`Filer.states`), it is read into his pages first, on the model's second lane, and the reply follows; a question is answered at once and read after. (Principle 3. On the Duo a statement is read in two to four seconds and a reply's first words take about five, so his words reach the page before the reply begins.)

## World

**The front page** is the world at a glance, set as a book's contents:
- its name, as a title; tapped, the menu of worlds (the stock menu: another world, New World, Rename, Delete);
- then his pages under each kind, the kind most lately added to first, and within it the page most lately added to first (by his own writing on it, or by words of his that went into it from the conversation): a page's name, and under it one line of his own writing from it. A dot stands by a page that has grown since he last opened it. No cards, rules between rows or disclosure arrows. A kind's heading is set as a page's own headings are (the app's heading, not iOS's dimmer list header) and, held, has its options (its fields, its name, deleting it); a page held and deleted goes to Recently Deleted;
- New Page, Connections and Recently Deleted are in the column.

**A page** is read as a wiki's entry is:
- at its head, one small line, a backward arrow and a name, that leads back the way he came, to the page before. The first page of a trail has none, only its room, as iOS keeps an empty bar over a first screen, so the title stands where it does under one (Kevin, 2026-11-30, of a Back on the first page that only brought out all his pages: "You can eliminate the back button going back to the menu if nothing else has been opened it's a little weird"). It stays at the top while the page scrolls, and what scrolls up under it dissolves over the height of a line, so no line is seen cut through its letters; at rest, nothing is under it and nothing is faded. Connections and Recently Deleted have the same line;
- its title; its kind (the line is kept, empty, on a page of no kind, so every page has one rhythm); its facts as names and values (empty ones are not shown). A fact whose name and value don't fit side by side (a long value, or large text) is one block: its name's line with its value close under it, the block as a whole the touch target; where the page is edited the block is the value's own control;
- his writing, set by the reading rules, names leading to their pages;
- where other pages mention it.
- Tapping his writing, the title or a fact edits it there, the caret where he tapped: the same page with the keyboard up, nothing moved. Done, or the keyboard going away, ends it. A new page opens ready to write on, the keyboard in its title.
- A fact reads the same while the page is edited as when it's read, and is changed the same way in both, by tapping its value: a typed one takes the keyboard there, a date in words opens iOS's calendar, "Yes" or "No" turns to the other, a page's name (underlined) opens a menu with Open first, then the names to change it to and New… (Kevin, 2026-11-29: "It's also not immediately evident how to edit these fields, at least the ones with a link"). A page is opened from a fact by that menu, not straight from the tap, so the tap always changes the fact; a name in his writing is still opened straight away. No pills, switches or arrows stand on the page.
- Words placed from what he said are marked. Where the page is read, only the ones he has just come for: those his last message put there, or those of the message whose line he tapped in the conversation; and the page opens with them in view, a third of the way down, whether he tapped or they landed beside the conversation. Where it's edited, every placed word is marked.
- Typing `@` in the writing lists the pages to link, in iOS's own popover with its arrow at the caret (Kevin, 2026-11-22): as wide as the column, under the caret's line or over it where there's more room, clear of the bar over the keyboard; a page's kind beside its name.
- A name tapped turns to its page, added to the trail. A screen turned to comes in from the trailing edge and goes back out by it.

**Connections and Recently Deleted** are World's own screens, each under the same line at its head, with its title where a page's is, in the app's face. Connections opens with the whole web in view, inside its leaf: where that makes its cards smaller than a touch target they are a picture, and a tap or a pinch brings a place to full size, where a card opens its page. New World asks nothing: it makes "My World" (or the next such name free) and opens it; he renames it from the same menu.

## What his words do

- **Automatic, with Undo, and never an approval.** (Kevin, 2026-11-26: "fill in the description based on things I said automatically".)
- **Verbatim.** His sentence goes in as he said it, tidied in capitals and punctuation only (docs/ai-charter.md). Nothing the companion wrote goes into a page.
- **Plain statements become facts** as well: a field and its value, in his words. A later statement that corrects one replaces it ("actually it's a bireme"), and the earlier value is kept in the page's changes.
- **A guess only adds.** "She" or "the guild" sent to the page just talked about fills an empty field or places its sentence; it never replaces or renames.
- **Install 3: what he is still wondering stays with its page,** in his words: a what-if, a "maybe", a question about a thing he has a page for is kept on that page under what he has settled, never as a fact. And **each page lists the moments in the conversation it was spoken of,** each leading back there. (How he works 4, 5.)
- Status lines say what is happening in plain words: "Adding to your pages…", "Searched Wikipedia for …".
- No totals, streaks, progress bars, badges or notifications.

## The few controls outside the box

| Where | Control |
|---|---|
| The pages drawer | the world's name (its menu); a page held: Rename…, Delete; Select (in the column): several deleted together |
| The Duo's column | by what's in front (The two leaves): folded, the other leaf, its drawer and its More; unfolded, both drawers and one More in two parts; a drawer out, what it makes |
| A page | the line at its head (back the way he came); his words themselves (tap to edit; names to follow) |
| Editing a page | Bold, Italic, lists; Focus (while the writing has the keyboard); Done, in one bar over the keyboard, at its trailing end. The kind's line is a menu: the page's type, Add Field, the type's fields |
| Focus mode | Exit Focus and Done, two circles at the top trailing corner of the writing, shown on entering and on a tap, then fading (docs/focus-mode.md) |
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

The app speaks iOS 26's design language and no other (Kevin, 2026-11-29: "Either our own theme and language entirely ... or just stick with Liquid Glass. It's an either or"; of the drawers, a Material Design panel with a shadow and a dark scrim, and fades painted under the box and the heads: "Disgusting please correct"). Two layers: **his content** (his writing, pages, the conversation, Connections' cards) on the plain background, and **what he moves with** (the box and its buttons and chips, Back, the column's buttons, the drawers, menus, sheets) in Liquid Glass floating over it. Nothing is painted to imitate either: no hand-drawn shadows, glows, scrims or fades. What scrolls under glass is softened by iOS's own scroll edge effect, which a bar attached to a screen (`safeAreaBar`) brings with it. A menu is revealed, not laid over: the content slides aside onto iOS's black ground, its corners the display's own curve, and the menu lies on the ground beside it (The two leaves); Back is a glass button. Where the app still draws a control of its own (Focus mode's paragraph dots, until they are iOS's page control), it is the next to go.

## Colour

Grey and white only, iOS's own dark greys one level up (never black), and no accent colour (Kevin, 2026-11-27: "All the mixture of cool and warm colors and random icon colors just seems unprofessional"). Dark only. Contrast is measured (APCA), not judged by eye.

| Token | Value | For |
|---|---|---|
| `surface.base`, `.raised`, `.raised2` | #1C1C1E, #2C2C2E, #3A3A3C | backgrounds; his message's bubble and cards are raised |
| `ink` | #E6E6E6 | his words, and the companion's replies: a soft white that doesn't glare over a long read |
| `ink2` | #C2C2C7 | what the app itself says: its sentences, labels, notes, dates, headings; and a preview line |
| `faint` | iOS's secondary colour | symbols, placeholders, disabled controls, large text only. Too dim for small text |
| `emphasis` | #FFFFFF | controls, Send, the dot on what's new |
| `rule`, `ruleStrong` | ink at 20%, 35% | lines and borders |

- Red only through iOS's delete role.
- A switch keeps iOS's own colour when it's on: tinted white like the other controls, on and off couldn't be told apart (first render, 2026-11-27).
- Links are underlined, not coloured.
- With Increase Contrast on, `ink` is #FFFFFF and `ink2` #DEDEE3.
- No glass in content, and no tint or background on bars: iOS draws its own. (Apple, Liquid Glass guidance.)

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
| `Leaves` | the two leaves and how they turn, folded and unfolded |
| `Box` | the box: +, the field, Send, and the names it finds |
| `ColumnBar` | the app's controls in the Duo's column, placed by iOS |
| `.sheetScaffold` | a sheet's bar and height, for browsing or for editing |
| `RunningHead`, `ScreenTitle` | the line at the head of a World screen: back the way he came; the title of one of World's own screens |
| `TitleMenu` | the front page's title, the world's name, with its menu |
| `ContentsList`, `EntityRow` | the front page as a book's contents; a page in it: its name, one line of its writing (its place kept where there is none yet), a dot after the name's last word while it's new |
| `PageTitle`, `ReadingType` | a page's title; his writing set by the reading rules |
| `inFactRow`, `FactBlock` | a fact's name and value side by side in a row, or stacked as one block where they don't fit |
| `Landing`, `DayLine` | what his words did (a page's name, his sentence or the fact, Undo, a rule at its left); the line where a day begins in the conversation |
| `FocusControls` | Exit Focus and Done over the writing in Focus mode |
| `.covered` | a screen of World with another over it: out of VoiceOver's way until it's uncovered |
| `EmptyState` | what's missing and how it fills: by talking |
| `UndoButton` | Undo |
| `Symbols` | one symbol a meaning |

Still set by hand, to move here: the message bubble and reply text, the notes under a reply (and the thought that opens from one), the cards of Connections, the lines of the Changes sheet.

Stock buttons, lists, menus, alerts and sheets are used as they are, never wrapped.

## Names

- A note is a **page**; projects are **worlds**; the two leaves are **Talk** and **World**; a page is read, or in **Edit** or **Focus** mode.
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
