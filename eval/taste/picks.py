"""Ranks the players of a blind reading from the reader's saved picks.

    python picks.py PICKS.json [--items ITEMS.jsonl] [--draws 4000]

Bradley-Terry strengths from who was picked over whom, a tie counted as half a win each way (the
ranking Chatbot Arena uses), with a faint prior game between every two players so one who only
won or only lost keeps a finite strength. For each player: how often it would be picked over an
opponent of average strength, with a 95% interval from a bootstrap of the picks (whole
conversations at a time when `--items` says which conversation each item is from, since picks
from one conversation aren't independent). For each pair: how often the first would be picked
over the second, and whether the interval leaves out an even chance. Prints numbers and names
only.
"""
from __future__ import annotations

import argparse
import json
import math
import random
from pathlib import Path

PRIOR = 0.1   # games' worth between every two players, split evenly
SEED = 20261128


def strengths(picks: list[dict], players: list[str]) -> dict[str, float]:
    """Bradley-Terry strengths (geometric mean 1) by the usual minorise-maximise steps."""
    index = {player: i for i, player in enumerate(players)}
    n = len(players)
    wins = [[0.0 if i == j else PRIOR / 2 for j in range(n)] for i in range(n)]   # wins[i][j]: i over j
    for pick in picks:
        if pick["pick"] == "skip" or pick["left"] not in index or pick["right"] not in index:
            continue
        left, right = index[pick["left"]], index[pick["right"]]
        if pick["pick"] == "tie":
            wins[left][right] += 0.5
            wins[right][left] += 0.5
        elif pick["pick"] == "left":
            wins[left][right] += 1
        else:
            wins[right][left] += 1
    p = [1.0] * n
    for _ in range(500):
        new = []
        for i in range(n):
            won = sum(wins[i][j] for j in range(n) if j != i)
            against = sum((wins[i][j] + wins[j][i]) / (p[i] + p[j]) for j in range(n) if j != i)
            new.append(won / against if against > 0 else p[i])
        mean = math.exp(sum(math.log(value) for value in new) / n)
        new = [value / mean for value in new]
        moved = max(abs(a - b) for a, b in zip(new, p))
        p = new
        if moved < 1e-10:
            break
    return dict(zip(players, p))


def chance(a: float, b: float) -> float:
    """How often a player of strength `a` is picked over one of strength `b`."""
    return a / (a + b)


def interval(values: list[float]) -> tuple[float, float]:
    """The 95% percentile interval of `values`."""
    ordered = sorted(values)
    return ordered[int(0.025 * (len(ordered) - 1))], ordered[int(math.ceil(0.975 * (len(ordered) - 1)))]


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("picks", type=Path)
    parser.add_argument("--items", type=Path, help="the items the page was built from, for each item's conversation")
    parser.add_argument("--draws", type=int, default=4000)
    args = parser.parse_args()

    saved = json.loads(args.picks.read_text(encoding="utf-8"))
    players = [player["key"] for player in saved["players"]]
    names = {player["key"]: player["name"] for player in saved["players"]}
    picks = [pick for pick in saved["picks"] if pick["pick"] != "skip"]
    conversation: dict[str, object] = {}
    if args.items:
        for line in args.items.read_text(encoding="utf-8").splitlines():
            if line.strip():
                item = json.loads(line)
                conversation[item["id"]] = item.get("conversation")
    groups: dict[object, list[dict]] = {}
    for pick in picks:
        groups.setdefault(conversation.get(pick["item"], pick["item"]), []).append(pick)
    clusters = list(groups.values())

    print(f"{len(picks)} picks ({sum(pick['pick'] == 'tie' for pick in picks)} called the same) in {len(clusters)} "
          f"{'conversations' if args.items else 'items'}; {len(saved['picks']) - len(picks)} skipped")
    if not picks:
        return
    point = strengths(picks, players)
    rng = random.Random(SEED)
    draws = [strengths([pick for cluster in rng.choices(clusters, k=len(clusters)) for pick in cluster], players) for _ in range(args.draws)]

    ranked = sorted(players, key=lambda player: -point[player])
    print("\n| | picked | same | passed over | picked over an average opponent | 95% interval |\n|---|---|---|---|---|---|")
    for player in ranked:
        wins = sum((pick["pick"] == "left" and pick["left"] == player) or (pick["pick"] == "right" and pick["right"] == player) for pick in picks)
        ties = sum(pick["pick"] == "tie" and player in (pick["left"], pick["right"]) for pick in picks)
        losses = sum(player in (pick["left"], pick["right"]) for pick in picks) - wins - ties
        low, high = interval([chance(draw[player], 1) for draw in draws])
        print(f"| {names[player]} | {wins} | {ties} | {losses} | {chance(point[player], 1):.0%} | {low:.0%} to {high:.0%} |")

    print("\n| first | second | met | first picked | same | second picked | first over second | 95% interval | |\n|---|---|---|---|---|---|---|---|---|")
    for i, first in enumerate(ranked):
        for second in ranked[i + 1:]:
            met = [pick for pick in picks if {pick["left"], pick["right"]} == {first, second}]
            first_picked = sum(pick["pick"] != "tie" and (pick["pick"] == "left") == (pick["left"] == first) for pick in met)
            same = sum(pick["pick"] == "tie" for pick in met)
            low, high = interval([chance(draw[first], draw[second]) for draw in draws])
            apart = "separated" if low > 0.5 or high < 0.5 else "not separated"
            print(f"| {names[first]} | {names[second]} | {len(met)} | {first_picked} | {same} | {len(met) - first_picked - same} | "
                  f"{chance(point[first], point[second]):.0%} | {low:.0%} to {high:.0%} | {apart} |")


if __name__ == "__main__":
    main()
