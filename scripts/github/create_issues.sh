#!/usr/bin/env bash
# Creates milestones, labels and one issue per row of docs/issues.csv.
# Usage: gh auth login, then run from the repo root:  ./scripts/github/create_issues.sh
# Safe to re-run: existing labels/milestones are reused; issues whose title already exists are skipped.
set -euo pipefail
CSV="docs/issues.csv"
REPO="$(gh repo view --json nameWithOwner -q .nameWithOwner)"
echo "Repo: $REPO"

declare -A MS=(
  [0]="Phase 0 · Setup"
  [1]="Phase 1 · MVP (replaces Excel)"
  [2]="Phase 2 · Operations"
  [3]="Phase 3 · Extras"
  [4]="Phase 4 · AI & Data Science"
)
existing_ms="$(gh api "repos/$REPO/milestones?state=all&per_page=100" -q '.[].title')"
for p in 0 1 2 3 4; do
  if ! grep -qxF "${MS[$p]}" <<<"$existing_ms"; then
    gh api "repos/$REPO/milestones" -f title="${MS[$p]}" >/dev/null
    echo "milestone created: ${MS[$p]}"
  fi
done

mklabel() { gh label create "$1" --color "$2" --force >/dev/null; }
mklabel "type:feature" 1D76DB
mklabel "type:bug" D73A4A
for p in 0 1 2 3 4; do mklabel "phase:$p" "$(printf '%s' 0E8A16 5319E7 FBCA04 C5DEF5 B60205 | cut -c$((p*6+1))-$((p*6+6)))"; done

existing_issues="$(gh issue list --state all --limit 1000 --json title -q '.[].title')"

python3 - "$CSV" <<'PY' | while IFS=$'\t' read -r id title phase module; do
import csv, sys
for r in csv.DictReader(open(sys.argv[1], encoding="utf-8")):
    print("\t".join([r["id"], r["title"], r["phase"], r["module"]]))
PY
  full="[$id] $title"
  if grep -qxF "$full" <<<"$existing_issues"; then echo "skip: $full"; continue; fi
  mlabel="module:${module%%.*}"
  mklabel "$mlabel" BFD4F2
  body=$(printf 'Spec ID: **%s**\nModule: %s\nPhase: %s\n\nSee docs/SPEC.md for rules and acceptance details.\n\n### Acceptance criteria\n- [ ] \n' "$id" "$module" "$phase")
  gh issue create --title "$full" --body "$body" \
    --label "type:feature" --label "phase:$phase" --label "$mlabel" \
    --milestone "${MS[$phase]}" >/dev/null
  echo "created: $full"
  sleep 1   # stay under GitHub's secondary rate limit
done
echo "Done."
