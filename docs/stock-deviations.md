# Where the app differs from stock iOS

Kevin, 2026-11-24: "I want to deviate as little from stock as possible, so flag
anywhere we deviate from a functionality that isn't provided by stock." This is
that list. Anything new that isn't iOS's own component or behaviour gets a line
here, with why, and is named to Kevin when it ships.

"Stock" means iOS's own component, used as it comes, in iOS's place for it.
Built from stock parts but arranged or behaving our own way still counts as a
deviation.

## Custom, and why

| What | What iOS has | Why it stays |
|---|---|---|
| **What his words did, straight under what he said and before the reply**, a page at a time: the page's name, each fact and sentence in his words, each with Undo; a rule down the side, no card | Nothing like it; ChatGPT's "Memory updated" is one line after the reply | Kevin, 2026-11-27: "into words that I can view"; 2026-11-28: "a lot of nothing from what I can see". A statement is read into his pages before its reply is asked for, so the world answers first. |
| **A page is edited by tapping its words** (no Edit button) | Notes edits on a tap too; a wiki has an Edit button | The page read and edited is the same page: the keyboard coming up is the only change. Edit is also in the page's More menu, and VoiceOver has an Edit action. |
| **Format bar** floating above the keyboard (Bold, Italic, two lists, Open for a link) | The keyboard's accessory bar; the edit menu's Format; the "Aa" formatting panel (`UITextFormattingViewController`) | Kevin allows this one. The accessory bar counts as keyboard on the Duo: it shortens the side column and pushes toolbar items into "•••". Its actions are iOS's own (`toggleBoldface`, `toggleItalics`); lists are the page's, undoable. iOS has no public call to show its "Aa" panel from an app's button. |
| **Focus and Done in the format bar** over the keyboard, at its end, while a page is being typed in | A navigation bar's buttons (on the Duo, in its side column); Notes keeps Done in its bar | Kevin, 2026-11-23: "the focus button should move either into the same bar as the formatting OR in its own button in line and next to it, maybe end aligned". Focus only while the writing has the keyboard; Done always, as the iPhone keyboard has no key to close it. |
| **The edit menu's Format** holds Bold, Italic, Bulleted List and Numbered List (Kevin, 2026-11-24: "Perfect") | iOS's Format: Bold, Italic, and More… (its whole Format panel: fonts, sizes, colours, text styles, alignment) | Pages keep only these; what More… offered was lost on the next redraw. iOS's own Bold and Italic, through the text view's public edit-menu delegate; its panel, if reached another way, offers only text styles and lists. |
| **`@` mention menu** (a popover of pages as you type `@`), iOS's own arrow at the caret (Kevin, 2026-11-22), as wide as the page's column, under the caret's line (over it where there's more room), clear of the bar over the keyboard; a page's kind beside its name, where Notes has a date | No public mention or autocomplete API for text views (Notes' `>>` is private); a popover that iOS places against the whole display | Nothing stock to use. Built from a stock popover and list cells. Left to iOS it crossed the fold and covered the conversation and the bar (review, 2026-11-28), so the page gives it its size and its side of the line. |
| **Title and fields above the writing**, inside the page's text view; the title a text view of its own, with "Title" shown while it's empty | Notes uses the first line as the title; a one-line text field with its own placeholder | The page's name and its fields are separate from the writing by design. The title wraps where the page is read and where it's edited (docs/design.md), which iOS's one-line field can't, so it's iOS's text view in both (`PageTitleView`); a text view has no placeholder of its own, so "Title" is a label under it. Return still goes on to the writing, and a pasted line break becomes a space. |
| **Empty fields hidden**, listed in Add Field's menu (one picked shows, ready to fill in) | Contacts shows only what's filled in and offers the rest in its Edit mode | Kevin, 2026-11-24: not every field of a type fits every page, and empty ones cluttered it. A page has no Edit mode, so the stock menu under the fields stands in for it. |
| **Focus mode** (one paragraph per page, sized to fit, never scrolls) | Nothing like it | Kevin's own feature (`docs/focus-mode.md`). |
| **Changes timeline** (a rail with a point per message) | A grouped list | Kevin: "it should be a timeline". |
| **Model download** (Wi-Fi only, resumes, repacks as it goes) | A background `URLSession` or Background Assets | The engine repacks the model while it streams, to avoid needing 29 GB at once; a stock download would need that done shard by shard. |
| **The conversation's layout**, as ChatGPT and Claude have it (2026-11-27, from comparing chat apps, after a large column with no bubble on each side was tried: "A little odd seeing the side of the text reversed"): the author's messages on the right in a bubble one step lighter than the background, in New York; the companion's replies on the left across the reading column (`Look.column`), at reading size; its thinking and what was filed smaller and grey; Send shown only once there's something to send | No chat view | iOS has none: stock text, arranged by the app. |
| **A field's value menu** (a menu around a picker) | A menu-style `Picker` | It holds actions too ("New Place…"), which a picker can't, and keeps a long page name on one line. |
| **A fact on a page reads as words while the page is edited**: a date in words (tapped, iOS's own calendar), "Yes" or "No" (tapped, the other), a name with no arrows (tapped, its menu) | A compact date picker's pill, a switch, a menu's up-and-down arrows | The page edited is the page read with the keyboard up, not a form (review, 2026-11-28; a form is what he fears). Each is still iOS's control underneath, with its VoiceOver value. Samples in the Edit Field sheet keep iOS's look. Stacked (a long value, or large text), a fact's name and value are one block and one control: tapping the name changes the value, and the field's own options are in the kind's menu. |
| **Files waiting to go with a message**, as small capsules above the message bar, each with ✕ (Kevin, 2026-11-25: "pdf or text analysis") | Messages shows attachments inside its field | iOS's text field can't hold attachments; the picker itself is iOS's own (`fileImporter`), and a PDF is read by PDFKit. |
| **Dark only** (Kevin, 2026-11-27: "Let's stop offering a light mode I'll never use it") | Following the phone's Light or Dark setting | His call. iOS's own switch for it: Info.plist's `UIUserInterfaceStyle` set to Dark. |
| **One look, grey and white only, as ChatGPT has it**: iOS's own elevated dark greys and text colours on every screen, every control white, no accent colour (Send a white circle, links underlined, what's new a white dot), red only to delete; his words and the companion's replies in a soft off-white (`Look.ink`), as pure white glares in long reading (Kevin, 2026-11-27: "easy to read chapter upon chapter") (Kevin, 2026-11-27: "All the mixture of cool and warm colors and random icon colors just seems unprofessional and poorly thought out") | Black backgrounds, blue accent | He found the black "cold and plain"; a warm grey with an amber accent then clashed with iOS's own cool menus, keyboard and glass, and icons came out amber in some places and white in others. iOS's own colours (`systemBackground` at the elevated level, `label`), set through a navigation container's background, the window's background and tint, and `tint(.primary)`. |
| **A page opens to be read, as a wiki entry** (Kevin, 2026-11-27: "I do love reading a good wiki", but not keeping one): the editor's page with typing off (docs/design.md, World), its title, kind, facts and writing where the editor has them, the names of the world's other pages linked, and "Mentioned In" quoting the sentences elsewhere that name it; a tap on his words edits them there | Notes opens every note ready to type | Pages are where he reads his world; the conversation is where he writes (the conversation first). A new page opens in the editor. Stock text, grid and buttons; the writing in iOS's own text view with typing off (not SwiftUI text), so its lines break exactly as the editor's; links through the text view's own delegate and iOS's `openURL`. |
| **Punctuation as print sets it, on a page read** (`Typeset`): curly quotes and apostrophes, true dashes and ellipses; what he typed is stored as he typed it (Kevin, 2026-11-27: "the text has to look gorgeous like it was printed") | Smart Punctuation, which changes the text as it's typed, and only while the keyboard setting is on | Shown only, so his writing is never changed, whatever the keyboard did. |
| **Connections**: his world as cards on a canvas that opens with the whole web in view (small cards are a picture; a tap or a pinch brings a place to full size, where a card opens its page), lines between pages that point to each other, faint dashed cards for names only mentioned, new ones glowing white and growing in (Kevin, 2026-11-27: "I want to feel like my world is growing itself and I'm uncovering it"; not a map: "I'd have to know the geology and geography of the world and I don't yet") | Nothing like it | Outer Wilds' ship log, which maps discoveries "by how they point to each other". Stock buttons on a SwiftUI canvas; Reduce Motion shows new cards without growing them. |
| **A white dot on a page's row** while the companion has made or added to it and he hasn't opened it; **page names underlined** where they lead to the page (what his words did, in the conversation) | No mark for what's new in a list | Watching his world grow is the pull to come back (Kevin: "Yes, that"), with no counts, streaks or badges, which the research found make apps stressful. |
| **One reading column and one margin** (docs/design.md): the page read and edited, and the conversation with its message bar, at most 30 em of the page font, about 63 characters a line, with 20 pt at the sides (`Look.column`, `Look.margin`); the page's writing set by the reading rules (`ReadingType`): lines an exact height that grows with their length (1.40 times the type size folded, 1.47 unfolded), hyphenated only where a line would be left well short, a lone last word pushed out | iOS's readable content guide; text views that don't hyphenate | One measure everywhere, set by the page font, so replies don't run across the unfolded screen and a long read stays comfortable (Kevin, 2026-11-27: "easy to read chapter upon chapter of text with ease"). |
| **Pasting and dropping as plain text** | Rich paste | Other apps' fonts and colours (black text, unreadable in dark mode) never get in. Through iOS's paste delegate. |

| **Pages as a gallery of cards** (Kevin, 2026-11-30: "The pages are like artifacts, cards that can later show the art but presently just have to show a preview of each of the page contents"): each card its name in New York, its kind, the first lines of his writing, on iOS's raised grey | A list | As Claude's Artifacts and ChatGPT's Space. A stock lazy grid, stock buttons and context menus; the tabs are a stock segmented picker; the search field is iOS's own. |

## Made stock on 2026-11-30 (the shell as Claude's and ChatGPT's)

Later that day (Kevin, of a swipe's Delete drawn white: "This action should go back to stock
Liquid Glass as should everything else that's custom"): a swipe's Delete in iOS's red; the
field's + and Send, the page going with a message and Focus mode's Exit and Done in iOS's glass
button styles; Focus mode's dots iOS's page control; the companion's thought iOS's disclosure
group; the download's progress iOS's own bar and value; empty and waiting states iOS's own.

Kevin, 2026-11-30: "Completely stock, Liquid Glass." Gone with the two leaves: the box over
every screen and its page-finding, the leaves turned by a swipe, both sliding drawers, the
buttons in the Duo's column, the hand-made Back in glass, the front page as a book's contents.
In their place, iOS's own: a split view's sidebar (folded, iOS's single stack), its list with
swipe to delete and Select, the title menu, navigation stacks with Back and the edge swipe,
toolbars, `.searchable`, and the inspector for a page beside a conversation.

## Made stock on 2026-11-24 (the audit)

- The split view: iOS lays it out; the app no longer moves the pages list while the Duo
  rotates, folds or unfolds.
- Back and the sidebar button never disappear while typing.
- Bold and Italic through iOS's own commands (with Undo).
- Paste and drop through iOS's paste delegate.
- A link's own long-press menu has Open.
- The model and version as the companion menu's title, not a disabled button.
