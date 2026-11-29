#!/usr/bin/env bash
# Renders the app's scenes (ci/scenes.txt) on the Duo simulator in one pose and saves, for
# each, a screenshot and the screen's accessibility tree (what ci/check_ui.py reads: every
# control's label, kind and frame).
#
#   ci/screenshots.sh <WorldEditor.app> <closed|open>
#
#   TIER=core|full    which scenes (default full); core is the quick set
#   ONLY="a b c"      only these scenes, whatever their tier
#   SHARD=1 SHARDS=2  this runner's share: every SHARDS-th scene (default all), so a
#                     pose's scenes can be split across runners
#
# Output: shots/<pose>/<scene>[-<variant>].png and .json, .metrics.json where the scene shows a
# page (its type, as the app measured it), and shots/<pose>/expected-<shard>.txt (every shot that
# should exist, so a missing one is noticed).
#
# A shot is taken when the app says its scene is on screen (it makes Documents/scene-ready in
# its data container, App/Sources/Scenes/SceneStage.swift), or else when the screen has
# stopped changing; never after a fixed wait: on a busy runner the app can take longer than
# any fixed wait to draw its first frame, and the shot was then of the black launch screen
# (2026-11-27: five of eight). Each shot's .settle file says which way it settled.
set -euo pipefail

APP="${1:?the built app}"
POSE="${2:?closed or open}"
TIER="${TIER:-full}"
ONLY="${ONLY:-}"
SHARD="${SHARD:-1}"
SHARDS="${SHARDS:-1}"
BUNDLE="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$APP/Info.plist")"
OUT="shots/$POSE"
mkdir -p "$OUT"
EXPECTED="$OUT/expected-$SHARD.txt"
: > "$EXPECTED"

# Show the on-screen keyboard instead of assuming a hardware keyboard.
defaults write com.apple.iphonesimulator ConnectHardwareKeyboard -bool false

[ -s devices.txt ] || python3 ci/pick_devices.py > devices.txt
IFS='|' read -r UDID NAME < devices.txt
echo "== $NAME ($UDID), $POSE, tier $TIER${ONLY:+, only: $ONLY}"
xcrun simctl boot "$UDID" 2>/dev/null || true
xcrun simctl bootstatus "$UDID" -b
xcrun simctl ui "$UDID" appearance dark   # as the app, which is dark only
xcrun simctl status_bar "$UDID" override --time 9:41 --batteryLevel 100 --cellularBars 4 || true
xcrun simctl install "$UDID" "$APP"
# Skip the one-time "slide to type" keyboard tip.
xcrun simctl spawn "$UDID" defaults write com.apple.keyboard.preferences DidShowContinuousPathIntroduction -bool true || true

# Runs a command for at most so many seconds (macOS has no `timeout`): one `axe` or `simctl`
# call that never returned held a whole job to its 40 minutes (2026-11-28).
limit() { perl -e 'alarm shift; exec @ARGV or exit 127' "$@"; }

# Displays: the Duo has an outer (lowest id) and an inner (highest id) one. Asking for one
# screenshot of a device with two fails, listing them.
DISPLAYS=$( (xcrun simctl io "$UDID" screenshot "$OUT/probe.png" 2>&1 || true) | sed -nE 's/.*--display=([0-9]+).*/\1/p' | sort -n)
rm -f "$OUT/probe.png"
OUTER=$(echo "$DISPLAYS" | head -1); INNER=$(echo "$DISPLAYS" | tail -1)
DISPLAY_ID="$OUTER"
if [ "$POSE" = open ]; then
  # `hinge` (installed by the workflow) unfolds the simulator; simctl has no fold command.
  command -v hinge >/dev/null || { echo "no hinge: can't unfold"; exit 1; }
  [ -n "$INNER" ] && [ "$INNER" != "$OUTER" ] || { echo "no inner display on $NAME"; exit 1; }
  limit 60 hinge -d "$UDID" open 2>&1 | sed 's/^/   hinge: /'   # (an unfold that fails ends the job: there'd be nothing to render)
  sleep 3
  # How the simulator holds the device, for the log: one unfolded shard in two has read no
  # tree at all ("inconsistent screen layout"), and what differs there isn't known yet.
  limit 20 hinge -d "$UDID" posture 2>&1 | sed 's/^/   posture: /' || true
  DISPLAY_ID="$INNER"
fi

# The screen's accessibility tree, as JSON with its keys in order: axe writes them in no
# fixed order, so two dumps of the same screen differed byte for byte. Folded, axe can
# first see the Duo's displays mid-change ("inconsistent screen layout. Try again."), so
# it is asked again (up to $2 times, each given TREE_SECONDS, default 25); what it said
# when it failed is kept in axe-errors-<shard>.txt.
tree() {
  local tries=0
  until limit "${TREE_SECONDS:-25}" axe describe-ui --udid "$UDID" 2> "$OUT/axe.err" \
        | python3 -c 'import json, sys; json.dump(json.load(sys.stdin), sys.stdout, sort_keys=True, indent=1)' > "$1" 2>/dev/null \
        && [ -s "$1" ]; do
    if (( ++tries >= ${2:-3} )); then
      { echo "== $1"; cat "$OUT/axe.err"; } >> "$OUT/axe-errors-$SHARD.txt"; rm -f "$1"
      return 1
    fi
    sleep 1
  done
}

# Whether axe can read this pose's tree at all (it couldn't when folded, 2026-11-27): if
# not, a shot settles by its picture instead, and has no tree to check.
TREES=unknown

# Unfolded, axe once read no tree in a whole shard, 31 scenes, saying "inconsistent screen
# layout" each time (2026-11-28): the unfold hadn't taken, as axe saw it. So the unfolded
# screen is read once before the first scene and, if it can't be, folded and unfolded again,
# twice at most. A fold that fails or hangs is noted, and the scenes go on.
if [ "$POSE" = open ]; then
  for again in 1 2 3; do
    tree "$OUT/unfolded.tmp" 4 && break
    [ "$again" -lt 3 ] || { echo "   (the unfolded screen still can't be read: see axe-errors-$SHARD.txt)"; break; }
    echo "   (the unfolded screen can't be read: folding and unfolding again)"
    limit 20 hinge -d "$UDID" posture 2>&1 | sed 's/^/   posture: /' || true
    limit 30 hinge -d "$UDID" close 2>&1 | sed 's/^/   hinge: /' || echo "   (hinge didn't close)"
    sleep 2
    limit 30 hinge -d "$UDID" open 2>&1 | sed 's/^/   hinge: /' || echo "   (hinge didn't open)"
    sleep 3
  done
  rm -f "$OUT/unfolded.tmp"
fi

# The app's data container, where its scene-ready marker is made (empty if it can't be found).
container() { xcrun simctl get_app_container "$UDID" "$BUNDLE" data 2>/dev/null || true; }

# Waits, for at most 25 s, for the scene's readiness marker. Folded, where the trees can't be
# read, it's the only way to know the screen is final rather than merely still.
ready() {
  local shot="$1" start=$SECONDS data
  data=$(container)
  [ -n "$data" ] || { echo "no app container: no marker" >> "$shot.settle"; return 1; }
  while (( SECONDS - start < 25 )); do
    if [ -e "$data/Documents/scene-ready" ]; then
      echo "$((SECONDS - start)) settled: the app's scene-ready marker" >> "$shot.settle"
      return 0
    fi
    sleep 0.25
  done
  echo "$((SECONDS - start)) no scene-ready marker: by the tree or picture" >> "$shot.settle"
  return 1
}

# Waits until the app's scene is ready (`ready`); if it never says so, for at most 25 s more,
# until the app has drawn and has stopped changing: the same tree twice running with more in
# it than a launch screen has; or, without trees, the same picture twice running that is more
# than a black screen.
settle() {
  local shot="$1" previous="" start size sum marked=no
  ready "$shot" && marked=yes
  start=$SECONDS
  if [ "$TREES" = unknown ]; then
    sleep 2
    if tree "$shot.tmp" 6; then TREES=yes; else TREES=no; echo "   (no accessibility trees in this pose: see axe-errors-$SHARD.txt)"; fi
    rm -f "$shot.tmp"
  fi
  [ "$marked" = yes ] && return 0
  while (( SECONDS - start < 25 )); do
    if [ "$TREES" = yes ]; then
      tree "$shot.tmp" 2 || { sleep 0.5; continue; }
      size=$(grep -c '"role":' "$shot.tmp" || true)
      sum=$(shasum "$shot.tmp" | cut -d' ' -f1)
      min=${MIN_ELEMENTS:-6}
    else
      xcrun simctl io "$UDID" screenshot --display="$DISPLAY_ID" "$shot.tmp" >/dev/null 2>&1 || { sleep 0.5; continue; }
      size=$(wc -c < "$shot.tmp" | tr -d ' ')
      sum=$(shasum "$shot.tmp" | cut -d' ' -f1)
      min=${MIN_PICTURE:-60000}
    fi
    echo "$((SECONDS - start)) $size $sum" >> "$shot.settle"
    if [ "$size" -ge "$min" ] && [ "$sum" = "$previous" ]; then
      echo "$((SECONDS - start)) settled: the same $([ "$TREES" = yes ] && echo tree || echo picture) twice" >> "$shot.settle"
      rm -f "$shot.tmp"; return 0
    fi
    previous="$sum"
    sleep 0.5
  done
  echo "$((SECONDS - start)) never settled" >> "$shot.settle"
  rm -f "$shot.tmp"
  return 1
}

# One shot: launch with the scene's arguments, wait for the screen to settle, tap a control
# by its label if the scene asks (for an open menu), then the picture and the tree.
shoot() {
  local name="$1" tap="$2"; shift 2
  local shot="$OUT/$name"
  echo "$name" >> "$EXPECTED"
  local began=$SECONDS data
  rm -f "$shot.settle"
  data=$(container)
  # The last scene's marker and measurements (the app removes them too, but CI may look first).
  [ -z "$data" ] || rm -f "$data/Documents/scene-ready" "$data/Documents/scene-metrics.json"
  # (Once in a hundred the simulator refuses a launch; the second try has always gone through.)
  limit 60 xcrun simctl launch --terminate-running-process "$UDID" "$BUNDLE" "$@" >/dev/null \
    || { sleep 3; limit 60 xcrun simctl launch --terminate-running-process "$UDID" "$BUNDLE" "$@" >/dev/null; } \
    || { echo "   $name: didn't launch"; return 1; }
  if ! settle "$shot"; then echo "   $name: never settled (see $name.settle)"; fi
  if [[ "$tap" == fold:* ]]; then
    # The device folded and unfolded under the screen, as a hand does it: what the screen
    # keeps (its place, its text, the keyboard) is in the measurements it goes on writing.
    local folds="${tap#fold:}" fold
    for ((fold = 1; fold <= folds; fold++)); do
      limit 30 hinge -d "$UDID" close >/dev/null 2>&1 || echo "   $name: fold $fold didn't close"
      sleep 1.5
      limit 30 hinge -d "$UDID" open >/dev/null 2>&1 || echo "   $name: fold $fold didn't open"
      sleep 1.5
      if (( fold % 5 == 0 )); then   # and turned on its side and back, as a hand turns it
        limit 30 hinge -d "$UDID" rotate left >/dev/null 2>&1 || echo "   $name: fold $fold didn't turn"
        sleep 1.5
        limit 30 hinge -d "$UDID" rotate right >/dev/null 2>&1 || echo "   $name: fold $fold didn't turn back"
        sleep 1.5
      fi
    done
    sleep 2   # its last measurements, written once a second
  elif [[ "$tap" == swipe:* ]]; then
    # A row swiped from its trailing end to its middle, as a thumb opens its actions: found by
    # its label in the tree, in the screen's points.
    local label="${tap#swipe:}" at
    at=$(limit 30 axe describe-ui --udid "$UDID" 2>/dev/null | python3 -c '
import json, sys
label = sys.argv[1]
def walk(n):
    if isinstance(n, list):
        for m in n:
            r = walk(m)
            if r: return r
        return None
    if (n.get("AXLabel") or "").startswith(label):
        f = n["frame"]
        return "%.0f %.0f %.0f" % (f["x"] + f["width"] - 12, f["y"] + f["height"] / 2, f["x"] + f["width"] / 2)
    return walk(n.get("children") or [])
print(walk(json.load(sys.stdin)) or "")' "$label")
    if [ -n "$at" ]; then
      read -r from y to <<<"$at"
      axe swipe --start-x "$from" --start-y "$y" --end-x "$to" --end-y "$y" --duration 0.3 --udid "$UDID" >/dev/null 2>&1 \
        || echo "   ${name}: couldn't swipe “${label}”"
    else
      echo "   ${name}: found no “${label}” to swipe"
    fi
    sleep 1
  elif [ -n "$tap" ]; then
    local tries=0
    until axe tap --label "$tap" --udid "$UDID" >/dev/null 2>&1; do
      # (Braces: a curly quote straight after the name was read as part of it on the runner,
      # and the unbound "variable" ended the whole shard at the first tap that failed, 2026-11-28.)
      (( ++tries < 4 )) || { echo "   ${name}: couldn't tap “${tap}”"; break; }
      sleep 1
    done
    sleep 1   # the menu's animation
  fi
  sleep 0.7   # the last animation (the keyboard, a push)
  # A slow runner's simulator refused a screenshot twice and left the set a picture short
  # (2026-11-28): asked up to four times, with longer to answer and to recover each time.
  local pause
  for pause in 0 2 5 10; do
    sleep "$pause"
    limit $((30 + 3 * pause)) xcrun simctl io "$UDID" screenshot --display="$DISPLAY_ID" "$shot.png" >/dev/null 2>&1 && [ -s "$shot.png" ] && break
    rm -f "$shot.png"
  done
  [ -s "$shot.png" ] || echo "   $name: no screenshot"
  # The tree is asked for whatever the first probe found: axe fails some of the time folded.
  # Without it the screen isn't checked, so two last, slower tries follow the usual three,
  # where trees can be read at all (where they can't, they'd only add a minute and a half a scene).
  tree "$shot.json" 3 || { [ "$TREES" != no ] && sleep 5 && TREE_SECONDS=45 tree "$shot.json" 2; } || echo "   $name: no tree"
  # The page's measurements, written with the marker (what ci/check_ui.py checks of the type).
  # Not after a tap: they were taken before it, and the picture may be of another screen.
  data=${data:-$(container)}
  if [ -z "$tap" ] && [ -n "$data" ] && [ -s "$data/Documents/scene-metrics.json" ]; then
    cp "$data/Documents/scene-metrics.json" "$shot.metrics.json"
  fi
  echo "   $name ($((SECONDS - began)) s)"
}

wanted() {   # scene tier
  # A probe (a test screen, not the app's) is rendered only when named.
  if [ -n "$ONLY" ]; then [[ " $ONLY " == *" $1 "* ]]; else [ "$2" != probe ] && { [ "$TIER" = full ] || [ "$2" = core ]; }; fi
}

trim() { sed -E 's/^[[:space:]]+|[[:space:]]+$//g' <<<"$1"; }

# name | tier | poses | variants | launch arguments | tap
count=0
while IFS='|' read -r name tier poses variants arguments tap; do
  name=$(trim "$name"); [[ -z "$name" || "$name" == \#* ]] && continue
  tier=$(trim "$tier"); poses=$(trim "$poses"); variants=$(trim "$variants"); tap=$(trim "${tap:-}")
  [[ " $poses " == *" $POSE "* ]] || continue
  wanted "$name" "$tier" || continue
  count=$((count + 1))
  [ $(((count - 1) % SHARDS)) -eq $((SHARD - 1)) ] || continue
  eval "args=($arguments)"   # the file is this repository's own
  for variant in $variants; do
    # One shot that fails (the app didn't launch, a tap found nothing) is reported and the
    # rest go on: a full run stopped dead at its first tapped scene (2026-11-27).
    case "$variant" in
      default)  shoot "$name" "$tap" "${args[@]}" || echo "   $name: FAILED" ;;
      large)    xcrun simctl ui "$UDID" content_size accessibility-large || true
                shoot "$name-large" "$tap" "${args[@]}" || echo "   $name-large: FAILED"
                xcrun simctl ui "$UDID" content_size large || true ;;
      contrast) xcrun simctl ui "$UDID" increase_contrast enabled || true
                shoot "$name-contrast" "$tap" "${args[@]}" || echo "   $name-contrast: FAILED"
                xcrun simctl ui "$UDID" increase_contrast disabled || true ;;
      *)        echo "   $name: unknown variant $variant" ;;
    esac
  done
done < ci/scenes.txt

ls -l "$OUT" | tail -n +2 | awk '{print $5, $9}' | grep -v settle || true

# If the app crashed in a scene, its shot is of the home screen; the crash reports say why.
mkdir -p "$OUT/crashes"
{ ls -t ~/Library/Logs/DiagnosticReports/*WorldEditor*.ips 2>/dev/null || true; } | head -4 | while read -r report; do
  cp "$report" "$OUT/crashes/$SHARD-$(basename "$report")" || true
done
rmdir "$OUT/crashes" 2>/dev/null || true

# Leaving the simulator running makes the runner's cleanup take ~45 s.
pkill -9 -f CoreSimulator || true
