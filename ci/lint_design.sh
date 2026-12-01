#!/usr/bin/env bash
# The design lint (docs/design.md): a screen is built only from the design system in
# App/Sources/DesignSystem/, so nothing outside it sets a font, colour, spacing, duration,
# bar or symbol of its own: not the shell, the features, the companion's code or the app.
# Only the debug scenes (App/Sources/Debug/) are left out. Runs on every push (the Linux job) and before every install
# (scripts/run-on-phone.sh).
#
# - ci/design-lint-baseline.txt lists the files not yet moved onto the design system;
#   their findings are counted, not failed. A listed file with no findings fails, so the
#   list only shrinks.
# - Beyond its rules: the shell and the features log nothing (the diagnostics do), the design
#   system names no app state, and no file is over 400 lines but those listed in
#   ci/length-baseline.txt, which only shrinks.
# - One line may be let through with a comment on it or on the line above:
#       // design-lint: allow(space) why this one is different
#   More than MAX_ALLOWED of those fails.
#
# Usage: ci/lint_design.sh [--all]      --all also prints the baseline files' findings
set -euo pipefail
cd "$(dirname "$0")/.."

SOURCES=App/Sources
BASELINE=ci/design-lint-baseline.txt
MAX_ALLOWED=12
[ "${1:-}" = "--all" ] && ALL=1 || ALL=0

# rule|pattern (extended regex, GNU grep)
RULES=(
  'font|\.font\(|\b(UI)?Font\.(system|custom|systemFont|preferredFont)\b|\.fontDesign\(|\.fontWeight\(|UIFont\(descriptor|\.preferredFont\(|withDesign\('
  'color|foregroundStyle\(\.(primary|secondary|tertiary|quaternary)\b|\.tint\(|\b(UI)?Color\.(red|orange|gray|white|black|system[A-Z]\w*|\w*[lL]abel)\b|\b(UI)?Color\((red|white|hue)|\)\.opacity\(0?\.[0-9]'
  'space|\.padding\(([^)]*[ (,])?[1-9]|\bspacing: *[1-9]|cornerRadius: *[0-9]|EdgeInsets\([^)]*[1-9]|constant: *-?[1-9]|([wW]idth|[hH]eight): *[1-9]'
  'motion|[dD]uration: *[0-9.]|\.delay\([0-9.]|UIView\.animate\('
  # A screen's own toolbar and title are iOS's (docs/design.md, The shell: "Completely stock"),
  # so they're the screen's; how a bar or sheet is set up is the design system's.
  'chrome|navigationBarTitleDisplayMode\(|toolbarVerticalBehavior\(|presentationDetents\(|containerBackground\(|listRowSeparator\(|listRowInsets\('
  'glass|glassEffect\(|UIGlassEffect|GlassEffectContainer'
  'symbol|system(Image|Name): *"'
  # Liquid Glass only (docs/design.md): nothing painted to imitate depth or glass.
  'paint|\.shadow\(|Gradient\b|\.blur\(|CAGradientLayer|layer\.shadow'
)
# rule::folders::pattern, a rule for some folders only. The shell and the features log
# nothing: what the phone's log says is the diagnostics' (WriterCore's DiagnosticLog, the engine's).
SCOPED=(
  'log::^App/Sources/(Shell|Features)/::\btrialLog\(|\bprint\(|\bNSLog\(|\bos_log\(|\bLogger\('
)

# The findings in one file, as "file:line: rule: source line".
findings() {
  local file="$1" entry rule pattern folders rest
  local active=("${RULES[@]}")
  for entry in "${SCOPED[@]}"; do
    rule="${entry%%::*}"; rest="${entry#*::}"; folders="${rest%%::*}"; pattern="${rest#*::}"
    [[ "$file" =~ $folders ]] && active+=("$rule|$pattern")
  done
  for entry in "${active[@]}"; do
    rule="${entry%%|*}"; pattern="${entry#*|}"
    { grep -nE -- "$pattern" "$file" || true; } | awk -v file="$file" -v rule="$rule" '
      BEGIN {
        # Lines let through: the one carrying the comment, and the one under it.
        marker = "design-lint: allow(" rule ")"
        while ((getline line < file) > 0) { n++; if (index(line, marker)) { allowed[n] = 1; allowed[n + 1] = 1 } }
        close(file)
      }
      {
        number = $0; sub(/:.*/, "", number)
        text = $0; sub(/^[0-9]+:/, "", text)
        if (text ~ /^[[:space:]]*\/\//) next          # a comment line
        if (number in allowed) next
        sub(/^[[:space:]]+/, "", text)
        printf "%s:%s: %s: %s\n", file, number, rule, text
      }'
  done
}

mapfile -t FILES < <(find "$SOURCES" -name '*.swift' \
  -not -path "$SOURCES/DesignSystem/*" -not -path "$SOURCES/Debug/*" | sort)
mapfile -t LISTED < <(grep -vE '^\s*(#|$)' "$BASELINE" 2>/dev/null || true)
listed() { local f; for f in "${LISTED[@]}"; do [ "$f" = "$1" ] && return 0; done; return 1; }

failed=0 tolerated=0
for file in "${FILES[@]}"; do
  found="$(findings "$file" | sort -t: -k2,2n -u)"
  count=$(printf '%s' "$found" | grep -c . || true)
  if listed "$file"; then
    if [ "$count" -eq 0 ]; then
      echo "error: $file has no findings left: remove it from $BASELINE"; failed=1
    else
      tolerated=$((tolerated + count))
      [ "$ALL" -eq 1 ] && printf '%s\n' "$found"
    fi
  elif [ "$count" -gt 0 ]; then
    printf '%s\n' "$found" | sed 's/^/error: /'; failed=1
  fi
done

# A file in the list that is gone should leave the list too.
for file in "${LISTED[@]}"; do
  [ -f "$file" ] || { echo "error: $file is in $BASELINE but no longer exists"; failed=1; }
done

allows=$(grep -rn --include='*.swift' 'design-lint: allow(' "$SOURCES" | grep -vc "^$SOURCES/\(DesignSystem\|Debug\)/" || true)
if [ "$allows" -gt "$MAX_ALLOWED" ]; then
  echo "error: $allows lines are let through with design-lint: allow, more than $MAX_ALLOWED"; failed=1
fi

# The design system holds no app state: it is what the screens are built from, not a screen.
# (Feature code moved into it would escape the lint.)
while IFS= read -r hit; do
  [ -n "$hit" ] || continue
  echo "error: $hit: the design system names app state"; failed=1
done < <(grep -rnE --include='*.swift' '\b(Library|Router|Companion|Swipe|AppModel|WorldSession|Navigator|PageModel)\b' "$SOURCES/DesignSystem" \
           | grep -vE '^[^:]+:[0-9]+:[[:space:]]*//' || true)

# Search is iOS's, placed by iOS (docs/design.md, Search; Kevin, 2026-12-01: "As always follow
# stock for the search", "I thought it was define 1 configuration and iOS handled everything"):
# a plain `.searchable`, with no placement or behaviour of the app's own: not the field's place,
# not a search button in a bar, not button-or-field. (Held to the bottom bar by the app, the
# sidebar's search was nowhere unfolded.) The one placement allowed says whose search it is, not
# where it goes: the sidebar's, unfolded, is the sidebar's (`.sidebar`), or iOS lays it across the
# window's foot, out from under the sidebar. Find in Page and Find in Conversation open iOS's
# find bar and aren't searches of this kind.
while IFS= read -r file; do
  while IFS= read -r hit; do
    [ -n "$hit" ] && { echo "error: $hit: search placed or shaped by the app, not by iOS"; failed=1; }
  done < <(grep -nE '\.searchable\([^)]*placement:|DefaultToolbarItem\(kind: \.search|\.searchToolbarBehavior\(' "$file" \
           | grep -vF 'placement: navigator.folded ? .automatic : .sidebar' \
           | grep -vF 'DefaultToolbarItem(kind: .search, placement: .bottomBar)   // beside New Conversation' | sed "s|^|$file:|" || true)
done < <(find "$SOURCES" -name '*.swift' -not -path "$SOURCES/DesignSystem/*" -not -path "$SOURCES/Debug/*" | sort)

# No file over LONGEST lines, but those listed in LENGTH_BASELINE, a list that only shrinks: a long
# file holds more than one thing.
LONGEST=400
LENGTH_BASELINE=ci/length-baseline.txt
mapfile -t LONG_LISTED < <(grep -vE '^\s*(#|$)' "$LENGTH_BASELINE" 2>/dev/null || true)
long_listed() { local f; for f in "${LONG_LISTED[@]}"; do [ "$f" = "$1" ] && return 0; done; return 1; }
long=0
while IFS= read -r file; do
  lines=$(wc -l < "$file")
  if long_listed "$file"; then
    long=$((long + 1))
    [ "$lines" -le "$LONGEST" ] && { echo "error: $file is $lines lines now: remove it from $LENGTH_BASELINE"; failed=1; }
  elif [ "$lines" -gt "$LONGEST" ]; then
    echo "error: $file is $lines lines, over $LONGEST: split it along what it holds"; failed=1
  fi
done < <(find "$SOURCES" -name '*.swift' -not -path "$SOURCES/Debug/*" | sort)
for file in "${LONG_LISTED[@]}"; do
  [ -f "$file" ] || { echo "error: $file is in $LENGTH_BASELINE but no longer exists"; failed=1; }
done

echo "design lint: ${#FILES[@]} files, ${#LISTED[@]} still on the baseline with $tolerated findings, $allows let through, $long files over $LONGEST lines"
exit "$failed"
