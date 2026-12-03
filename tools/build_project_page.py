"""Builds site/project.html from README.md and the source files.

Run from the repository root:  python3 tools/build_project_page.py
"""
import json
import pathlib

ROOT = pathlib.Path(__file__).resolve().parent.parent
FILES = [
    ("realm/uhodl.gno", "goals, deposits, withdraw, break"),
    ("realm/plans.gno", "savings plans and the reward pool"),
    ("realm/pool.gno", "community pool math"),
    ("realm/composable.gno", "deposits from other contracts"),
    ("realm/json.gno", "JSON views for the web app"),
    ("realm/render.gno", "gnoweb pages"),
    ("realm/gnomod.toml", "module file"),
    ("realm/z_flow_test.gno", "scenario tests"),
    ("realm/z_plans_test.gno", "plan tests"),
    ("realm/unit_test.gno", "unit and admin tests"),
    ("giftjar/giftjar.gno", "example contract that pays into Uhodl"),
    ("giftjar/giftjar_test.gno", "Gift Jar tests"),
    ("deploy.sh", "deploy to Onyx"),
]

data = {
    "readme": (ROOT / "README.md").read_text(),
    "files": [{"path": p, "note": n, "text": (ROOT / p).read_text()} for p, n in FILES],
}
page = (ROOT / "tools/project_template.html").read_text()
page = page.replace("__DATA__", json.dumps(data).replace("</", "<\\/"))
(ROOT / "site/project.html").write_text(page)
print("wrote site/project.html,", len(page), "bytes")
