"""Generate the offline Flutter asset in a release checkout."""
import json
import os
from pathlib import Path
import re
import subprocess


def sections(body):
    body = re.sub(r"<!--.*?(?:-->|\Z)", "", body or "", flags=re.S)
    notes = []
    heading = "Changes"
    active = False
    for line in body.splitlines():
        line = line.strip()
        if re.match(r"^#{1,2}\s", line):
            if active:
                break
            active = line.casefold() == "## patch notes"
        elif active and line.startswith("### "):
            heading = line[4:].strip()
        elif active and line:
            line = re.sub(r"^[-*+]\s+", "", line)
            label = re.match(r"^\*\*(.+?)\*\*\s*(.+)$", line)
            if not notes or notes[-1]["heading"] != heading:
                notes.append({"heading": heading, "items": []})
            notes[-1]["items"].append(list(label.groups()) if label else ["", line])
    return notes


def generate(pages, commits, winter):
    entries = {}
    for page in pages:
        for pr in page:
            if not pr["merged_at"] or pr["merge_commit_sha"] not in commits:
                continue
            content = sections(pr["body"])
            if not content:
                continue
            title = pr["title"].strip()
            key = "winter" if title.casefold() == "winter update" else f"pr-{pr['number']}"
            entries[key] = dict(id=key, title=title, date=pr["merged_at"][:10],
                                sections=content, merged=pr["merged_at"], number=pr["number"])
    result = sorted(entries.values(), key=lambda e: (e["merged"], e["number"]), reverse=True)
    for entry in result:
        del entry["merged"], entry["number"]
    if "winter" not in entries:
        result.append(winter)
    return result


if __name__ == "__main__":
    asset = Path("app/assets/patch_notes.json")
    winter = next(p for p in json.loads(asset.read_text(encoding="utf-8")) if p["id"] == "winter")
    endpoint = f"repos/{os.environ['GITHUB_REPOSITORY']}/pulls?state=closed&base=main&per_page=100"
    pages = json.loads(subprocess.check_output(["gh", "api", "--paginate", "--slurp", endpoint]))
    commits = set(subprocess.check_output(["git", "rev-list", "HEAD"], text=True).splitlines())
    asset.write_text(json.dumps(generate(pages, commits, winter), ensure_ascii=False), encoding="utf-8")
