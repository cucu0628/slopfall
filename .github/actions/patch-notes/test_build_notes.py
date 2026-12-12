import unittest
from pathlib import Path

from build_notes import generate, sections


class PatchNotesTest(unittest.TestCase):
    def test_only_public_section(self):
        template = Path(__file__).resolve().parents[2] / "pull_request_template.md"
        self.assertEqual(sections(template.read_text(encoding="utf-8")), [])
        body = """Internal
## Patch Notes
<!-- hidden -->
- Faster loading
### Balance
- **Ranger** Shorter cooldown
## Testing
Private details"""
        self.assertEqual(sections(body), [
            {"heading": "Changes", "items": [["", "Faster loading"]]},
            {"heading": "Balance", "items": [["Ranger", "Shorter cooldown"]]},
        ])

    def test_only_merged_in_this_build_newest_first(self):
        winter = {"id": "winter"}
        pr = dict(number=1, title="Update", merged_at="2026-01-02T10:00:00Z",
                  body="## Patch Notes\n- Faster loading", merge_commit_sha="abc")
        pages = [[pr, dict(pr, number=2, merged_at=None), dict(pr, number=3, body=None)],
                 [dict(pr, number=4, merge_commit_sha="future"),
                  dict(pr, number=5, merged_at="2026-02-02T10:00:00Z")]]
        result = generate(pages, {"abc"}, winter)
        self.assertEqual([p["id"] for p in result], ["pr-5", "pr-1", "winter"])
        self.assertEqual(result[0]["date"], "2026-02-02")
        updated = generate([[dict(pr, title="Winter Update")]], {"abc"}, winter)
        self.assertEqual([p["id"] for p in updated], ["winter"])
        self.assertIn("sections", updated[0])
