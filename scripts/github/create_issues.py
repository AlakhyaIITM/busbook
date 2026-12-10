#!/usr/bin/env python3
"""Create milestones, labels and one issue per row of docs/issues.csv.

Uses only the GitHub REST API through `gh api`, so it needs the GitHub CLI
logged in (`gh auth login`). Safe to re-run: existing milestones and labels
are reused, and issues whose title already exists are skipped.

Usage (from the repo root):
    python3 scripts/github/create_issues.py OWNER/REPO
"""
import csv
import json
import subprocess
import sys
import time

MILESTONES = {
    "0": "Phase 0 · Setup",
    "1": "Phase 1 · MVP (replaces Excel)",
    "2": "Phase 2 · Operations",
    "3": "Phase 3 · Extras",
    "4": "Phase 4 · AI & Data Science",
}
PHASE_COLORS = {"0": "0E8A16", "1": "5319E7", "2": "FBCA04", "3": "C5DEF5", "4": "B60205"}


def gh(method, path, fields=None, paginate=False):
    cmd = ["gh", "api", "-X", method, path]
    if paginate:
        cmd.append("--paginate")
    if fields is not None:
        cmd += ["--input", "-"]
    out = subprocess.run(cmd, input=json.dumps(fields) if fields is not None else None,
                         capture_output=True, text=True)
    if out.returncode != 0:
        raise RuntimeError(f"{method} {path} failed: {out.stderr.strip() or out.stdout.strip()}")
    text = out.stdout.strip()
    if not text:
        return None
    if paginate:  # --paginate concatenates JSON arrays: ][ between pages
        text = "[" + text.strip()[1:-1].replace("]\n[", ",").replace("][", ",") + "]"
    return json.loads(text)


def main():
    if len(sys.argv) != 2 or "/" not in sys.argv[1]:
        sys.exit(__doc__)
    repo = sys.argv[1]
    rows = list(csv.DictReader(open("docs/issues.csv", encoding="utf-8")))
    base = f"repos/{repo}"

    # Milestones
    existing = {m["title"]: m["number"] for m in gh("GET", f"{base}/milestones?state=all&per_page=100", paginate=True)}
    ms_number = {}
    for phase, title in MILESTONES.items():
        if title not in existing:
            existing[title] = gh("POST", f"{base}/milestones", {"title": title})["number"]
            print(f"milestone created: {title}")
        ms_number[phase] = existing[title]

    # Labels
    have = {l["name"] for l in gh("GET", f"{base}/labels?per_page=100", paginate=True)}
    wanted = {"type:feature": "1D76DB", "type:bug": "D73A4A"}
    wanted.update({f"phase:{p}": c for p, c in PHASE_COLORS.items()})
    wanted.update({f"module:{r['module'].split('.')[0]}": "BFD4F2" for r in rows})
    for name, color in wanted.items():
        if name not in have:
            gh("POST", f"{base}/labels", {"name": name, "color": color})
            print(f"label created: {name}")

    # Issues
    titles = {i["title"] for i in gh("GET", f"{base}/issues?state=all&per_page=100", paginate=True)}
    created = 0
    for r in rows:
        title = f"[{r['id']}] {r['title']}"
        if title in titles:
            print(f"skip: {title}")
            continue
        body = (f"Spec ID: **{r['id']}**  \nModule: {r['module']}  \nPhase: {r['phase']}\n\n"
                "See [docs/SPEC.md](../blob/main/docs/SPEC.md) for rules and details.\n\n"
                "### Acceptance criteria\n- [ ] \n")
        gh("POST", f"{base}/issues", {
            "title": title,
            "body": body,
            "labels": ["type:feature", f"phase:{r['phase']}", f"module:{r['module'].split('.')[0]}"],
            "milestone": ms_number[r["phase"]],
        })
        created += 1
        print(f"created: {title}", flush=True)
        time.sleep(1.2)  # stay under GitHub's secondary rate limit for content creation
    print(f"Done. {created} issues created.")


if __name__ == "__main__":
    main()
