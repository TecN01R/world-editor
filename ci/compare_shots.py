#!/usr/bin/env python3
"""Compares two sets of CI's screenshots, picture by picture (docs/design-review.md, rule 24:
nothing changed that wasn't meant to).

    python3 -I ci/compare_shots.py <reviewed set> <new set>

Each set is a directory as ci/fetch_screenshots.sh leaves it (closed/ and open/ inside). Prints
every picture that differs, how much of it, and the part that does, in points; pictures only in
one set are NEW or GONE. A picture not listed is the same in both. What differs is then looked
at: a change of a few thousandths is a caret or the keyboard's predictions, more is a screen
that moved. (Written after a fix to one screen moved ten others, 2026-11-29, which no reviewer
of the changed screens alone would have seen.)
"""
import glob
import os
import sys

from PIL import Image, ImageChops

POINTS_ACROSS = {"closed": 466, "open": 951}
FAINT = 24   # a difference under this, of 255, is the JPEG's


def main(reviewed, new):
    rows = []
    for pose, across in POINTS_ACROSS.items():
        names = {os.path.basename(p) for root in (reviewed, new) for p in glob.glob(f"{root}/{pose}/*.jpg")}
        for name in sorted(names):
            before, after = f"{reviewed}/{pose}/{name}", f"{new}/{pose}/{name}"
            if not os.path.exists(before):
                rows.append((pose, name, "NEW"))
                continue
            if not os.path.exists(after):
                rows.append((pose, name, "GONE"))
                continue
            a, b = Image.open(before).convert("L"), Image.open(after).convert("L")
            if a.size != b.size:
                rows.append((pose, name, "another size"))
                continue
            differs = ImageChops.difference(a, b).point(lambda v: 255 if v > FAINT else 0)
            box = differs.getbbox()
            if box is None:
                continue
            share = differs.histogram()[255] / (a.size[0] * a.size[1])
            scale = a.size[0] / across
            rows.append((pose, name, f"{100 * share:.2f}%", "at", tuple(round(v / scale) for v in box)))
    for row in rows:
        print(*row)
    print(f"{len(rows)} pictures differ, or are in one set only")


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    main(sys.argv[1], sys.argv[2])
