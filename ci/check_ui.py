#!/usr/bin/env python3
"""Checks every rendered screen's accessibility tree against the rules of
docs/design-review.md that can be measured rather than judged by eye.

    ci/check_ui.py <trees>        <trees>/<pose>/<scene>.json, as ci/screenshots.sh saves them,
                                  and <scene>.metrics.json beside them where the scene shows a page

Prints one line per finding: "<pose>/<scene>: rule <n>: what, where". Exits 1 if there are
any, or if a screen that was photographed has no tree to check. The rule numbers are
docs/design-review.md's:

     0  the app is on the screen at all (a scene that crashed shows the home screen)
     3  text starts at the side margin and nothing is drawn off the screen
     9  every control is at least 44 pt in both directions
    10  every control has a VoiceOver label
    13  the writing's line height is what its measure calls for (docs/design.md, Reading),
        in the picture too: the step between its lines' baselines, measured in the pixels
    14  the writing's lines hold 68 characters or fewer (the median of its full lines; one line
        of narrow letters may run longer); at the default text size 36 to 40 in a
        folded column, 60 to 66 in the full 570 pt one
    15  no three lines of the writing in a row end with a hyphen
    16  read, no line of the writing begins with a dash (print keeps it with the word before)
    17  read and edited, a page's title and kind sit within 1 pt, and its lines break alike

Rules 13 to 17 read what the app measured of the page (App/Sources/Scenes/SceneMetrics.swift);
a scene without those measurements is left out of them. Rule 13 also reads the screenshot
(<trees>/../<pose>/<scene>.jpg, with ImageMagick), where both are there: what the app says of
its own layout isn't proof of what it drew.

A test screen for the Duo (a scene named probe-…) isn't the app's and isn't checked.

What iOS draws itself is left out: its bars' buttons (38 pt in the Duo's side column), the
keyboard, scroll bars, and the size of a stock switch or date picker (their rows are held
to 44 pt instead). A link inside a sentence is as tall as its line. A control inside a
labelled control (a menu's own button) is that control.
"""
import json
import pathlib
import re
import shutil
import subprocess
import sys

APP = "World Editor"   # the root element's label while the app is in front
TARGET = 44
MARGIN = 20
CONTROLS = {"Button", "PopUpButton", "CheckBox", "Switch", "Link", "MenuButton", "Slider", "Stepper"}
INPUTS = {"TextField", "TextArea", "SecureTextField", "SearchField"}
TEXT = {"StaticText", "Heading"}
# iOS's own: drawn and sized by the system, whatever the app does.
SYSTEM_LABELS = {"Hide Sidebar", "Show Sidebar", "Typing Predictions"}
SYSTEM_GROUPS = {"Toolbar", "Tab Bar", "Typing Predictions", "Typing Predict"}
KEYBOARD_KEYS = {"space", "return", "shift", "delete", "numbers", "Dictate", "Emoji"}
# Stock controls whose own size iOS fixes.
STOCK_SIZED = {"CheckBox", "Switch", "Link"}
STOCK_SIZED_LABELS = {"Date Picker", "Sheet Grabber"}
SHEET_BAR = "Nav bar"
# Scenes whose content is a canvas that pans both ways: what's off its sides is only out of view.
PANNING = ("connections",)
# Scenes whose open part is iOS's own, laid out by iOS: its overflow menu (rows 42 pt tall) and a
# row swiped open (the row slid past the screen's edge, its action buttons iOS's size).
IOS_OWNS = ("world-more", "talk-more", "pages-swipe")
# Test screens for the Duo (App/Sources/Scenes/Probes.swift): not the app's, so not checked.
PROBE = "probe-"


def flatten(node, ancestors=(), out=None):
    """Every element with the labelled groups it sits inside."""
    out = [] if out is None else out
    if isinstance(node, list):
        for child in node:
            flatten(child, ancestors, out)
        return out
    out.append((node, ancestors))
    # (A sheet's own bar has no label: it goes by what iOS calls it, "Nav bar".)
    label = SHEET_BAR if node.get("role_description") == SHEET_BAR else node.get("AXLabel") or node.get("AXUniqueId") or ""
    inside = ancestors + ((node.get("type"), label),)
    for child in node.get("children") or []:
        flatten(child, inside, out)
    return out


def frame(e):
    f = e.get("frame") or {}
    return f.get("x", 0), f.get("y", 0), f.get("width", 0), f.get("height", 0)


def where(e):
    x, y, w, h = frame(e)
    return f"at {x:.0f},{y:.0f} size {w:.0f}×{h:.0f}"


def short(text):
    """One line of at most 60 characters, for a finding."""
    text = " ".join(str(text).split())
    return text if len(text) <= 60 else text[:59] + "…"


def name(e):
    return short(e.get("AXLabel") or e.get("title") or e.get("AXValue") or e.get("AXUniqueId") or "(no label)")


# What the tree knows three of the app's screens by (rule 10, a screen under another): the
# hint of the front page's menu of worlds (`FrontPage`), the start of the label of the line at
# a screen's head (`RunningHead`), and Focus mode's way out (`FocusControls`).
WORLD_MENU_HINT = "Switches, creates and manages worlds"
BACK_TO = "Back to "
EXIT_FOCUS = "Exit Focus"


def check(tree, pans=False, pose=None, ios_owns=False):
    elements = flatten(tree)
    if not elements:
        return ["no elements"]
    front = elements[0][0].get("AXLabel") or ""
    if front != APP:
        return [f"rule 0: the app isn't on screen (“{short(front)}” is): it crashed or never opened"]
    # The root reports the display in its natural pose; unfolded, the content is turned. The
    # display's own width for the pose tells which way the root is: how far the elements reach
    # misled once (one reaching past the screen put a sheet's whole content "off its side"), so
    # it decides only for a pose that isn't known.
    _, _, width, height = frame(elements[0][0])
    across = POINTS_ACROSS.get(pose)
    if across:
        turned = abs(height - across) < abs(width - across)
    else:
        reach = max((frame(e)[0] + frame(e)[2] for e, _ in elements[1:]), default=width)
        turned = reach > width * 1.2 and reach <= height + 1
    if turned:
        width, height = height, width

    def leaf_width(x):
        """The width of the leaf an element at `x` is in: unfolded, two leaves meet on the
        fold, and a list's row as wide as its leaf is a row, not text off the margin."""
        fold = width / 2
        return width if width < 900 else (fold if x < fold - 1 else width - fold)

    # The keyboard, when it's up: everything from its prediction bar down is iOS's.
    labels = {e.get("AXLabel") for e, _ in elements if e.get("type") == "Button"}
    keyboard_top = None
    # (Return is Next where the keyboard is a title's, so the keyboard is known by its other keys too.)
    if "space" in labels and labels & {"return", "shift", "delete", "Next", "next"}:
        keys = [frame(e)[1] for e, _ in elements if e.get("type") == "Button"
                and (e.get("AXLabel") in KEYBOARD_KEYS or len(e.get("AXLabel") or "") == 1) and frame(e)[3] > 0]
        keyboard_top = min(keys) - 60   # its row of predictions sits above the first row of keys

    def system(e, ancestors):
        if any(label in SYSTEM_GROUPS for _, label in ancestors) or e.get("AXLabel") in SYSTEM_LABELS:
            return True
        if (e.get("AXLabel") or "").lower().find("scroll bar") >= 0:
            return True
        # (A text view's own scroll indicator, where iOS names it by its pages: "0 pages".)
        if e.get("type") == "Slider" and re.fullmatch(r"\d+ pages?", e.get("AXLabel") or ""):
            return True
        return keyboard_top is not None and frame(e)[1] >= keyboard_top

    found = []
    # Rule 10: a screen with another over it isn't VoiceOver's to read (docs/design.md, World).
    # The front page is known by its menu of worlds, a screen over it by the line at its head,
    # Focus mode by its Exit. (The tree leaves out what is hidden from VoiceOver: the leaf that
    # isn't in front is never in it. The front page stayed in it under a page through two
    # renders, 2026-11-28, and was only seen by a reviewer reading the tree.)
    front_page = any(e.get("type") == "PopUpButton" and e.get("help") == WORLD_MENU_HINT for e, _ in elements)
    headed_screen = any(e.get("type") == "Button" and (e.get("AXLabel") or "").startswith(BACK_TO) for e, _ in elements)
    focus_mode = any(e.get("type") == "Button" and e.get("AXLabel") == EXIT_FOCUS for e, _ in elements)
    if front_page and (headed_screen or focus_mode):
        found.append("rule 10: the front page is in the accessibility tree under the screen over it")
    if focus_mode and headed_screen:
        found.append("rule 10: the screen under Focus mode is in the accessibility tree")
    labelled_frames = {tuple(round(v) for v in frame(e)) for e, _ in elements
                       if (e.get("AXLabel") or e.get("title")) and e.get("type") != "Group"}
    seen_targets = set()
    for e, ancestors in elements[1:]:
        kind = e.get("type")
        x, y, w, h = frame(e)
        if kind == "Group" or w <= 0 or h <= 0 or system(e, ancestors):
            continue
        # The leaf that isn't in front (docs/design.md, The two leaves) lies wholly past the
        # screen's side, one swipe away: it has scenes of its own, and isn't checked in this one.
        if x + w <= 1 or x >= width - 1:
            continue
        if kind in CONTROLS and any(a in CONTROLS and label for a, label in ancestors):
            continue   # part of the labelled control it sits in
        rounded = tuple(round(v) for v in (x, y, w, h))
        labelled = bool(e.get("AXLabel") or e.get("title"))

        # Rule 3: on the screen, and text from the margin. What is scrolled out of view above
        # or below isn't off the screen, so only what shows is held to its sides; and a canvas
        # that pans both ways (Connections) is left out.
        showing = y < height and y + h > 0
        # (An unlabelled picture larger than the screen on every side is iOS's own, behind a sheet.)
        backdrop = kind == "Image" and not labelled and x < 0 and y < 0 and x + w > width and y + h > height
        if showing and not pans and not ios_owns and not backdrop and (x < -1 or x + w > width + 1):
            found.append(f"rule 3: {kind} “{name(e)}” runs off the side of the screen, {where(e)} (screen {width:.0f}×{height:.0f})")
        elif showing and not pans and not ios_owns and kind in TEXT and x < MARGIN - 0.5 and w < 0.8 * leaf_width(x):
            # (A list's row is one element as wide as the list, its text inset within it.)
            found.append(f"rule 3: {kind} “{name(e)}” starts {x:.0f} pt from the edge, inside the {MARGIN} pt margin")

        # Rule 10: a label, on the control or on something drawn exactly over it.
        if kind in CONTROLS | INPUTS and not labelled and rounded not in labelled_frames:
            found.append(f"rule 10: {kind} without a label, {where(e)}" + (f" (value “{short(e.get('AXValue'))}”)" if e.get("AXValue") else ""))

        # Rule 9: big enough to touch. A control inside another of the same frame counts once.
        # (The buttons of a sheet's own bar are iOS's, at iOS's size: 40 pt on the Duo.)
        stock = (kind in STOCK_SIZED or e.get("AXLabel") in STOCK_SIZED_LABELS
                 or any(label == SHEET_BAR for _, label in ancestors))
        # (Not on the canvas that pans and zooms, Connections: it opens with the whole web in
        # view, its cards a picture where they're smaller than a touch target; a tap anywhere
        # brings that place to full size, where a card is a button again.)
        if kind in CONTROLS and not stock and not pans and not ios_owns and e.get("enabled", True) and rounded not in seen_targets:
            seen_targets.add(rounded)
            if w < TARGET - 0.5 or h < TARGET - 0.5:
                found.append(f"rule 9: {kind} “{name(e)}” is {w:.0f}×{h:.0f}, under {TARGET} pt, {where(e)}")
    return found


# docs/design.md, Reading: line height over type size, by the measure in em, a straight line between.
LEADING = [(12, 1.30), (16, 1.40), (24, 1.40), (28, 1.47)]
LEADING_TOLERANCE = 0.02
MOST_CHARS = 68
FOLDED_CHARS, FOLDED_COLUMN = (36, 40), 400   # columns narrower than this are the folded one
FULL_CHARS, FULL_COLUMN = (60, 66), 570
# Read and edited: the same page, compared for rule 17.
PAIRS = {"page-read": "page-edit", "page-read-chapter": "page-edit-chapter",
         "page-read-long-title": "page-edit-long-title", "page-read-notes": "page-edit-typing"}
# Edited pages that have scrolled to their caret: compared only by what scrolling leaves alone.
SCROLLED = {"page-edit-typing"}
VARIANTS = ("-large", "-contrast")
WITHIN = 1
# Where the writing starts under the title, read against edited: each fact between them may
# round a pixel its own way (five stacked facts at the large text size came to 1.67 pt).
START_WITHIN = 2
# A page's median line length is judged from this many full lines: three were too few to tell
# (a page of three short paragraphs measured 35 against 36 to 40, 2026-11-28).
FULL_LINES_TO_TELL = 6
# Scenes whose writing has marked words: the mark behind the lines hides where their ink
# begins, so the picture's line pitch isn't measured there (the app's own figures still are).
MARKED = ("page-read-landed",)


def leading(em):
    """The line height docs/design.md sets for a measure of `em`, over the type size."""
    if em <= LEADING[0][0]:
        return LEADING[0][1]
    for (a, low), (b, high) in zip(LEADING, LEADING[1:]):
        if em <= b:
            return low + (high - low) * (em - a) / (b - a)
    return LEADING[-1][1]


def variant(stem):
    """A shot's scene and variant: "page-read-large" is page-read, large."""
    for v in VARIANTS:
        if stem.endswith(v):
            return stem[:-len(v)], v
    return stem, ""


def check_writing(stem, metrics):
    """Rules 13 to 16, of the page's writing."""
    writing = metrics.get("writing")
    if not writing:
        return []
    found = []
    font, line, column = writing.get("font", 0), writing.get("line", 0), writing.get("column", 0)
    # What counts is the line height as drawn (`pitch`, from the laid-out lines); what the
    # paragraph style sets (`line`) only matters when the two disagree: the first renders drew
    # 24.7 pt lines under a style that said 26.67, and a check of the setting alone passed them.
    pitch = writing.get("pitch", 0)
    drawn = pitch or line
    if font > 0 and column > 0:
        em, ratio = column / font, drawn / font
        want = leading(em)
        if abs(ratio - want) > LEADING_TOLERANCE:
            found.append(f"rule 13: the writing's lines are drawn {drawn:g} pt apart, {ratio:.2f} times its {font:g} pt type, "
                         f"not {want:.2f} for its {em:.1f} em measure")
        if pitch and abs(pitch - line) > 0.5:
            found.append(f"rule 13: the writing's lines are drawn {pitch:g} pt apart but its style sets {line:g}")
    run = writing.get("hyphenRun", 0)
    if run >= 3:
        found.append(f"rule 15: {run} of the writing's lines in a row end with a hyphen "
                     f"({writing.get('hyphens', 0)} of its {writing.get('lines', 0)} lines do)")
    # Read, the page shows print's punctuation; edited, what was typed, which may break anywhere.
    if stem.startswith("page-read") and writing.get("dashStarts", 0):
        found.append(f"rule 16: {writing['dashStarts']} of the writing's lines begin with a dash")
    longest, chars, full = writing.get("longest", 0), writing.get("chars", 0), writing.get("full", 0)
    if chars > MOST_CHARS:
        found.append(f"rule 14: the writing's full lines have {chars} characters (median; the longest {longest}), over {MOST_CHARS}")
    # The ranges hold at the default text size, on a page with lines enough to tell.
    if variant(stem)[1] != "-large" and full >= FULL_LINES_TO_TELL:
        if column < FOLDED_COLUMN:
            wanted = FOLDED_CHARS
        elif abs(column - FULL_COLUMN) <= WITHIN:
            wanted = FULL_CHARS
        else:
            wanted = None   # a column the ranges don't cover
        if wanted and not wanted[0] <= chars <= wanted[1]:
            found.append(f"rule 14: the writing's full lines have {chars} characters (median), not {wanted[0]} to "
                         f"{wanted[1]}, in its {column:g} pt column")
    return found


# The Duo's two displays, in points across, as a screenshot shows them.
POINTS_ACROSS = {"closed": 466, "open": 951}
LIGHT = "47%"   # text is light on the dark page: a pixel lighter than this is ink
# What may lie between two lines besides the line height, in em (docs/design.md, Reading):
# nothing, a list's items' spacing, a paragraph's. A page of one-line items shows only those.
SPACINGS = (0, 0.25, 0.5)


def ink_rows(image, left, right, top, down):
    """How many light pixels each of the `down` rows of `image` from `top` has between the
    columns `left` and `right`."""
    wide = right - left
    raw = subprocess.run(["convert", str(image), "-crop", f"{wide}x{down}+{left}+{top}", "+repage", "-colorspace", "Gray",
                          "-threshold", LIGHT, "-depth", "8", "gray:-"], capture_output=True, check=True).stdout
    return [raw[y * wide:(y + 1) * wide].count(255) for y in range(len(raw) // wide)]


def baselines(ink, type_px):
    """The rows lines of text sit on: each run of rows with ink about as tall as the type, and
    in it the lowest row with half as much ink as its fullest (below that are the descenders)."""
    found, top = [], None
    for y, light in enumerate(ink + [0]):
        if light and top is None:
            top = y
        elif not light and top is not None:
            if 0.35 * type_px <= y - top <= 1.7 * type_px:
                fullest = max(ink[top:y])
                base = y - 1
                while base > top and ink[base] < 0.5 * fullest:
                    base -= 1
                found.append(base)
            top = None
    return found


def drawn_pitch(image, pose, writing):
    """The writing's line height as the picture shows it, in points, and a pixel's size in
    points: the smallest step between its lines' baselines that at least three pairs of lines
    share (a paragraph's or a list's spacing only adds to it). None if it can't tell."""
    font = writing.get("font", 0)
    if font <= 0 or pose not in POINTS_ACROSS or not shutil.which("convert"):
        return None
    size = subprocess.run(["convert", str(image), "-format", "%w %h", "info:"], capture_output=True, text=True, check=True)
    across, down = map(int, size.stdout.split())
    scale = across / POINTS_ACROSS[pose]
    x, width = writing.get("x", 0), writing.get("width", 0)
    left, right = max(0, int(x * scale)), min(across, int((x + width) * scale))
    if right <= left:
        return None
    type_px = font * scale
    # Only the rows the writing itself is on: above it are the page's title and facts, in the
    # same column. (At the large text size the writing started below the screen, and the
    # facts' lines were measured as its own: third render, 2026-11-28.)
    y, height = writing.get("y", 0), writing.get("height", down / scale)
    top, bottom = max(0, int(y * scale)), min(down, int((y + height) * scale))
    if bottom <= top:
        return None
    lines = baselines(ink_rows(image, left, right, top, bottom - top), type_px)
    steps = sorted(b - a for a, b in zip(lines, lines[1:]) if 1.05 * type_px <= b - a <= 1.8 * type_px)
    alike = [step for step in steps if step <= steps[0] + 1]
    if len(alike) < 3:
        return None
    return alike[len(alike) // 2] / scale, 1 / scale


def check_drawn(pose, metrics, image):
    """Rule 13 in the picture: the writing's lines are as far apart as its style sets."""
    writing = metrics.get("writing")
    if not writing or not image.exists() or image.stem.startswith(MARKED):
        return []
    measured = drawn_pitch(image, pose, writing)
    if measured is None:
        return []
    pitch, pixel = measured
    line, font = writing.get("line", 0), writing.get("font", 0)
    if all(abs(pitch - (line + spacing * font)) > 1.5 * pixel for spacing in SPACINGS):
        return [f"rule 13: the picture shows the writing's lines {pitch:.1f} pt apart; its style sets {line:g}"]
    return []


def check_pairs(measured):
    """Rule 17: each page read and edited, in one pose and variant."""
    found = []
    for stem, read in sorted(measured.items()):
        scene, v = variant(stem)
        if scene not in PAIRS:
            continue
        other = PAIRS[scene] + v
        edited = measured.get(other)
        if edited is None:
            continue
        scrolled = PAIRS[scene] in SCROLLED
        # Scrolled, the title and the kind's line have moved up the screen with the page.
        title_keys = ("x", "width", "height") if scrolled else ("x", "y", "width", "height")
        a, b = read.get("title"), edited.get("title")
        if a and b and any(abs(a[k] - b[k]) > WITHIN for k in title_keys):
            found.append((other, f"rule 17: the title is at {a['x']:g},{a['y']:g} size {a['width']:g}×{a['height']:g} "
                                 f"read ({stem}) and {b['x']:g},{b['y']:g} size {b['width']:g}×{b['height']:g} edited"))
        a, b = read.get("kind"), edited.get("kind")
        if a and b and not scrolled and abs(a["y"] - b["y"]) > WITHIN:
            found.append((other, f"rule 17: the kind's line starts at {a['y']:g} read ({stem}) and {b['y']:g} edited"))
        # The writing starts as far under the title: what stands between them (the kind's line,
        # the facts) takes the same room read and edited, so nothing moves when Edit begins.
        # From the title's top, which scrolling doesn't change. (A page of no kind was 16 pt
        # longer edited at the large text size, and no reviewer saw it: 2026-11-28.)
        above = [m["writing"]["y"] - m["title"]["y"] for m in (read, edited)
                 if m.get("title") and "y" in (m.get("writing") or {})]
        if len(above) == 2 and abs(above[0] - above[1]) > START_WITHIN:
            found.append((other, f"rule 17: the writing starts {above[0]:g} pt under the title's top read ({stem}) "
                                 f"and {above[1]:g} edited"))
        # The writing is set alike: the same column, type and line height. Its lines needn't
        # break at the same words, since reading shows print's punctuation (a curly quote, a
        # true dash) where the editor shows what was typed; but about as many lines.
        a, b = read.get("writing") or {}, edited.get("writing") or {}
        if a and b:
            # (The column to within a pixel: a leaf half the display wide falls between pixels,
            # and the two text views round it their own ways, a third of a point apart.)
            for key, what, within in (("column", "column", 0.5), ("font", "type size", 0.01), ("line", "line height", 0.01)):
                if abs(a.get(key, 0) - b.get(key, 0)) > within:
                    found.append((other, f"rule 17: the writing's {what} is {a.get(key):g} read ({stem}) and {b.get(key):g} edited"))
            if abs(a.get("lines", 0) - b.get("lines", 0)) > max(1, 0.03 * a.get("lines", 0)):
                found.append((other, f"rule 17: the writing takes {a.get('lines')} lines read ({stem}) and {b.get('lines')} edited"))
    return found


def main(root):
    trees = pathlib.Path(root)
    total = scenes = 0
    for path in sorted(p for p in trees.glob("*/*.json")
                       if not p.name.endswith(".metrics.json") and not p.name.startswith(PROBE)):
        scenes += 1
        try:
            found = check(json.loads(path.read_text()), pans=path.stem.startswith(PANNING), pose=path.parent.name,
                          ios_owns=path.stem.startswith(IOS_OWNS))
        except (ValueError, KeyError, TypeError) as error:
            found = [f"tree unreadable: {error}"]
        for line in found:
            print(f"{path.parent.name}/{path.stem}: {line}")
        total += len(found)
    for pose in sorted(p for p in trees.iterdir() if p.is_dir()):
        measured = {}
        for path in sorted(p for p in pose.glob("*.metrics.json") if not p.name.startswith(PROBE)):
            stem = path.name[:-len(".metrics.json")]
            try:
                measured[stem] = json.loads(path.read_text())
                found = check_writing(stem, measured[stem])
            except (ValueError, KeyError, TypeError) as error:
                found = [f"measurements unreadable: {error}"]
            else:
                try:   # beside what the measurements said, not instead of it
                    found += check_drawn(pose.name, measured[stem], pose.parent.parent / pose.name / f"{stem}.jpg")
                except (OSError, ValueError, subprocess.CalledProcessError) as error:
                    found.append(f"picture unreadable: {error}")
            for line in found:
                print(f"{pose.name}/{stem}: {line}")
            total += len(found)
        try:
            pairs = check_pairs(measured)
        except (KeyError, TypeError) as error:
            pairs = [("(pairs)", f"measurements unreadable: {error}")]
        for stem, line in pairs:
            print(f"{pose.name}/{stem}: {line}")
        total += len(pairs)
    # A screen that was photographed but whose elements couldn't be read wasn't checked at all.
    unchecked = sorted(f"{picture.parent.name}/{picture.stem}" for picture in trees.parent.glob("*/*.jpg")
                       if (trees / picture.parent.name).is_dir() and not picture.name.startswith(PROBE)
                       and not (trees / picture.parent.name / f"{picture.stem}.json").exists())
    for screen in unchecked:
        print(f"{screen}: not checked: its elements couldn't be read")
    print(f"{total} findings in {scenes} screens" + (f"; {len(unchecked)} more not checked" if unchecked else ""))
    return 1 if total or unchecked else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1] if len(sys.argv) > 1 else "shots"))
