"""Text handling shared by the scorers: Markdown taken off before texts are compared, plain
counts of a reply's shape, and splitting a text into pieces a 512-token model can read."""
from __future__ import annotations

import math
import re
from typing import Callable

import regex

_FENCE = re.compile(r"^\s{0,3}(```|~~~)")
_RULE = re.compile(r"^\s{0,3}([-*_])(?:\s*\1){2,}\s*$")
_SETEXT = re.compile(r"^\s{0,3}=+\s*$")
_HEADING = re.compile(r"^\s{0,3}#{1,6}(?:\s+|$)")
_HEADING_CLOSE = re.compile(r"\s+#+\s*$")
_QUOTE = re.compile(r"^\s{0,3}(?:>\s?)+")
_LIST = re.compile(r"^\s*(?:[-*+\u2022\u25e6\u2023]|\d{1,9}[.)])\s+(?:\[[ xX]\]\s+)?")
_TABLE_DELIMITER = re.compile(r"^\s*\|?\s*:?-+:?\s*(?:\|\s*:?-+:?\s*)*\|?\s*$")
_LINK_DEFINITION = re.compile(r"^\s{0,3}\[[^\]]+\]:\s+\S+")
_IMAGE = re.compile(r"!\[([^\]]*)\]\((?:[^()\s]|\([^()]*\))*(?:\s+\"[^\"]*\")?\)")
_LINK = re.compile(r"\[([^\]]+)\]\((?:[^()\s]|\([^()]*\))*(?:\s+\"[^\"]*\")?\)")
_REFERENCE_LINK = re.compile(r"\[([^\]]+)\]\[[^\]]*\]")
_AUTOLINK = re.compile(r"<((?:https?://|mailto:)[^>\s]+)>")
_BREAK = re.compile(r"<br\s*/?>", re.IGNORECASE)
_HTML = re.compile(
    r"</?(?:a|b|blockquote|code|del|details|div|em|h[1-6]|hr|i|img|kbd|li|mark|ol|p|pre|s|small|span|strong|sub|summary|sup"
    r"|table|tbody|td|th|thead|tr|u|ul)(?:\s[^<>]*)?/?>", re.IGNORECASE)
_CODE = re.compile(r"(`+)(.+?)\1")
_BOLD = re.compile(r"(\*\*|__)(?=\S)(.+?)(?<=\S)\1")
_EMPHASIS = [
    re.compile(r"(\*\*\*|___)(?=\S)(.+?)(?<=\S)\1"),
    _BOLD,
    re.compile(r"(~~)(?=\S)(.+?)(?<=\S)\1"),
    re.compile(r"(?<![\w*])(\*)(?=[^\s*])(.+?)(?<=[^\s*])\1(?![\w*])"),
    re.compile(r"(?<![\w_])(_)(?=[^\s_])(.+?)(?<=[^\s_])\1(?![\w_])"),
]
_ESCAPE = re.compile(r"\\([\\`*_{}\[\]()#+\-.!|>~])")
# Where an escaped character waits while the marks come off: a private-use copy of it.
_HELD = 0xF0000
_HOLD = re.compile(f"[{chr(_HELD)}-{chr(_HELD + 0x7F)}]")


def _is_table_delimiter(line: str) -> bool:
    return "|" in line and "-" in line and bool(_TABLE_DELIMITER.match(line))


def _cells(row: str) -> list[str]:
    row = row.strip()
    row = row[1:] if row.startswith("|") else row
    row = row[:-1] if row.endswith("|") and not row.endswith("\\|") else row
    return [cell.strip() for cell in re.split(r"(?<!\\)\|", row)]


def _inline(line: str) -> str:
    """A line's words without its inline marks: links and images as their text, code and
    emphasis as what they hold, HTML tags and backslash escapes gone."""
    line = _ESCAPE.sub(lambda m: chr(_HELD + ord(m.group(1))), line)   # `\*` is a star, not a mark
    line = _IMAGE.sub(r"\1", line)
    line = _LINK.sub(r"\1", line)
    line = _REFERENCE_LINK.sub(r"\1", line)
    line = _AUTOLINK.sub(r"\1", line)
    line = _HTML.sub("", _BREAK.sub(" ", line))
    line = _CODE.sub(r"\2", line)
    for pattern in _EMPHASIS:
        previous = None
        while previous != line:   # nested marks come off from the outside in
            previous, line = line, pattern.sub(r"\2", line)
    line = line.replace("**", "").replace("__", "")   # a mark left open, or closed on another line
    return _HOLD.sub(lambda m: chr(ord(m.group()) - _HELD), line)


def _blocks(text: str) -> list[tuple[str, str]]:
    """`text` line by line, each with what it is: text, heading, item, rule, table (a row of
    one), delimiter (a table's second line), code, fence, definition (of a link) or blank."""
    lines = text.replace("\r\n", "\n").replace("\r", "\n").split("\n")
    out: list[tuple[str, str]] = []
    fence: str | None = None
    in_table = False   # between a table's first line and the first line without a `|`
    for n, line in enumerate(lines):
        opened = _FENCE.match(line)
        if fence is not None:
            if opened and opened.group(1) == fence:
                fence = None
                out.append(("fence", line))
            else:
                out.append(("code", line))
            continue
        if opened:
            fence, in_table = opened.group(1), False
            out.append(("fence", line))
            continue
        if not line.strip():
            in_table = False
            out.append(("blank", line))
        elif in_table and "|" in line:
            second = out[-1][0] == "table" and (len(out) < 2 or out[-2][0] != "table") and _is_table_delimiter(line)
            out.append(("delimiter" if second else "table", line))
        elif "|" in line and n + 1 < len(lines) and _is_table_delimiter(lines[n + 1]):
            in_table = True
            out.append(("table", line))
        else:
            in_table = False
            if _RULE.match(line):
                out.append(("rule", line))
            elif _SETEXT.match(line) and out and out[-1][0] == "text":
                out.append(("rule", line))
            elif _HEADING.match(line):
                out.append(("heading", line))
            elif _LIST.match(line):
                out.append(("item", line))
            elif _LINK_DEFINITION.match(line):
                out.append(("definition", line))
            else:
                out.append(("text", line))
    return out


def strip_markdown(text: str) -> str:
    """`text` as its words alone: headings, list items and quotes without their markers,
    emphasis and code without their marks, links and images as their text, a table as its
    cells (a row a line), and no rule lines, code fences or link definitions. Paragraphs stay
    apart, a blank line between them."""
    out: list[str] = []
    for kind, line in _blocks(text):
        if kind in ("rule", "fence", "delimiter", "definition"):
            out.append("")
        elif kind == "code":
            out.append(line.rstrip())
        elif kind == "table":
            out.append(" ".join(cell for cell in map(_inline, _cells(line)) if cell))
        else:
            line = _QUOTE.sub("", line)
            if kind == "heading" or _HEADING.match(line):
                line = _HEADING_CLOSE.sub("", _HEADING.sub("", line))
            line = _LIST.sub("", line)
            out.append(_inline(line).strip())
    return re.sub(r"\n{3,}", "\n\n", "\n".join(out)).strip()


# What ChatGPT's offers to do more begin with (apostrophes straightened first).
OFFERS = ("would you like", "do you want", "want me to", "shall i", "should i", "if you'd like", "if you would like",
          "let me know if")
_OFFER = re.compile(r"(?<!\w)(?:" + "|".join(re.escape(offer) for offer in OFFERS) + r")(?!\w)", re.IGNORECASE)
# A character shown as an emoji: one that is by default, one made so by U+FE0F, or a flag.
_EMOJI = regex.compile(r"\p{Emoji_Presentation}|\p{Emoji}\ufe0f|\p{Regional_Indicator}{2}")
_CLUSTER = regex.compile(r"\X")
# What may follow a reply's last sentence without being part of it.
_CLOSERS = regex.compile(r"[\s\"'\u201d\u2019)\]*_\p{Extended_Pictographic}\ufe0f\u200d]+$")


def shape(text: str) -> dict[str, float]:
    """Plain counts of how a reply is laid out, from its Markdown: no judgement in them.
    `words` are those left once the Markdown is off; the endings look at its last line."""
    blocks = _blocks(text)
    kinds = [kind for kind, _ in blocks]
    lines = [line for kind, line in blocks if kind not in ("code", "fence")]
    plain = strip_markdown(text)
    last = plain.rsplit("\n", 1)[-1].replace("\u2019", "'") if plain else ""
    return {
        "words": len(plain.split()),
        "headings": kinds.count("heading"),
        "list_items": kinds.count("item"),
        "bold_spans": sum(len(_BOLD.findall(line)) for line in lines),
        "tables": kinds.count("delimiter"),
        "rule_lines": kinds.count("rule"),
        "emoji": sum(1 for cluster in _CLUSTER.findall(text) if _EMOJI.search(cluster)),
        "ends_with_question": float(_CLOSERS.sub("", last).endswith("?")),
        "ends_with_offer": float(bool(_OFFER.search(last))),
        "has_question": float("?" in plain),
    }


def log_length_ratio(words: float, reference_words: float) -> float:
    """ln(reply's words / reference's words); an empty text counts as one word."""
    return math.log(max(words, 1) / max(reference_words, 1))


_SENTENCE = re.compile(r"(?<=[.!?])\s+")


def chunks(text: str, count: Callable[[str], int], limit: int = 400) -> list[str]:
    """`text` in pieces of at most `limit` tokens by `count`, for a model that reads 512:
    whole paragraphs (set apart by blank lines) are packed together in order while they fit;
    a paragraph too long by itself is packed line by line, a line too long sentence by
    sentence, a sentence too long word by word."""
    separators = ("\n\n", "\n", " ")

    def pieces(part: str, level: int) -> list[str]:
        if level == 0:
            return [p for p in re.split(r"\n\s*\n", part) if p.strip()]
        if level == 1:
            return [p for p in part.split("\n") if p.strip()]
        return [p for p in (_SENTENCE.split(part) if level == 2 else part.split()) if p]

    def pack(part: str, level: int) -> list[str]:
        packed: list[str] = []
        current = ""
        for piece in pieces(part, level):
            joined = current + separators[min(level, 2)] + piece if current else piece
            if count(joined) <= limit:
                current = joined
                continue
            if current:
                packed.append(current)
            if count(piece) <= limit or level == 3:
                current = piece
            else:
                smaller = pack(piece, level + 1)
                packed += smaller[:-1]
                current = smaller[-1] if smaller else ""
        return packed + ([current] if current else [])

    return pack(text.strip(), 0) if text.strip() else []
