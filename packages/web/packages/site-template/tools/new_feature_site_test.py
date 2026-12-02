#!/usr/bin/env python3
"""Tests for new_feature_site.py.

Each test runs the real script against the real starter, into a temp dir standing in for a site
repo, the way a new site's owner runs it.

Run: python3 tools/new_feature_site_test.py
"""
from __future__ import annotations

import contextlib
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import unittest
from collections.abc import Iterator
from pathlib import Path

SCRIPT = Path(__file__).resolve().parent / "new_feature_site.py"
STARTER_SITE = SCRIPT.parent.parent / "starters" / "feature-site" / "site"
TOKEN = re.compile(rb"__SITE_[A-Z]+__")

SITE = [
    "--id", "demo-feature", "--name", 'Demo "Feature"', "--domain", "demofeature.example", "--port", "5299",
]
APP = "websites/sites/demo-feature"
# A site.json as the starter writes it: what --force recognises as its own.
STARTER_JSON = json.dumps({
    "$schema": "../websites/external/adhsdk/packages/web/packages/site-template/schema/site.schema.json",
    "output": "websites/sites/demo-feature",
})
CONTENT = ("src/content/site/site.json", "src/content/site/home.json", "src/landing.json", "src/landing.tsx")


def run(*args: str) -> subprocess.CompletedProcess[str]:
    return subprocess.run([sys.executable, str(SCRIPT), *args], capture_output=True, text=True)


class NewFeatureSiteTest(unittest.TestCase):
    def setUp(self) -> None:
        self._tmp = tempfile.TemporaryDirectory()
        self.repo = Path(self._tmp.name)

    def tearDown(self) -> None:
        self._tmp.cleanup()

    @contextlib.contextmanager
    def fresh_site(self) -> Iterator[Path]:
        """An empty site/ for one subTest, removed afterwards whether or not the case passed."""
        site = self.repo / "site"
        shutil.rmtree(site, ignore_errors=True)
        site.mkdir()
        try:
            yield site
        finally:
            shutil.rmtree(site, ignore_errors=True)

    def start(self, *extra: str) -> dict:
        result = run("--site", str(self.repo), *SITE, *extra)
        self.assertEqual(result.returncode, 0, result.stderr)
        return json.loads(result.stdout)

    def test_renders_every_starter_file_with_the_id_in_directory_names(self) -> None:
        out = self.start()
        site = self.repo / "site"
        expected = {
            p.relative_to(STARTER_SITE).as_posix().replace("__SITE_ID__", "demo-feature")
            for p in STARTER_SITE.rglob("*") if p.is_file() and p.name != ".DS_Store"
        }
        written = {p.relative_to(site).as_posix() for p in site.rglob("*") if p.is_file()}
        self.assertEqual(written, expected)
        self.assertEqual(sorted(out["wrote"]), sorted(f"site/{rel}" for rel in expected))
        self.assertTrue((site / "app-routes/(demo-feature)/demo-feature.css").is_file())

    def test_substitutes_the_id_pascal_name_domain_and_port(self) -> None:
        self.start()
        site = self.repo / "site"
        config = json.loads((site / "site.json").read_text())
        self.assertEqual(config["output"], APP)
        self.assertEqual(config["port"], 5299)
        self.assertEqual(config["siteUrl"], "https://demofeature.example")
        layout = (site / "app-routes/(demo-feature)/layout.tsx").read_text()
        self.assertIn("export default function DemoFeatureLayout(", layout)
        self.assertIn('className="adh-demo-feature"', layout)
        self.assertIn('import "./demo-feature.css";', layout)
        self.assertIn('id: "demo-feature"', (site / "src/site.config.ts").read_text())
        self.assertIn("const PORT = 5299;", (site / "app-root/playwright.config.ts").read_text())

    def test_no_token_is_left_in_any_output(self) -> None:
        self.start()
        for path in self.repo.rglob("*"):
            if path.is_file():
                self.assertIsNone(TOKEN.search(path.read_bytes()), path)
                self.assertNotIn("__SITE_", str(path.relative_to(self.repo)))

    def test_binary_art_is_copied_byte_for_byte(self) -> None:
        self.start()
        for rel in ("public/site/og.png", "app-routes/favicon.ico", "app-routes/apple-icon.png"):
            self.assertEqual((self.repo / "site" / rel).read_bytes(), (STARTER_SITE / rel).read_bytes(), rel)

    def test_writes_placeholder_content_when_absent(self) -> None:
        out = self.start()
        app = self.repo / APP
        self.assertEqual(sorted(out["content"]["wrote"]), sorted(f"{APP}/{rel}" for rel in CONTENT))
        self.assertEqual(out["content"]["kept"], [])
        copy = json.loads((app / "src/content/site/site.json").read_text())
        # The name is JSON-escaped where it lands in a JSON file.
        self.assertEqual(copy["name"], 'Demo "Feature"')
        self.assertTrue(copy["$generated"].startswith("PLACEHOLDER"))
        landing = json.loads((app / "src/landing.json").read_text())
        self.assertEqual(landing["hero"]["headline"], 'Demo "Feature"')
        self.assertEqual(landing["hero"]["blocks"], [])
        self.assertEqual(landing["sections"], [])
        self.assertIn("from sites/demo-feature.md", (app / "src/landing.tsx").read_text())

    def test_never_overwrites_existing_content(self) -> None:
        app = self.repo / APP
        (app / "src").mkdir(parents=True)
        (app / "src/landing.json").write_text('{"mine": true}\n')
        out = self.start()
        self.assertEqual((app / "src/landing.json").read_text(), '{"mine": true}\n')
        self.assertEqual(out["content"]["kept"], [f"{APP}/src/landing.json"])
        self.assertNotIn(f"{APP}/src/landing.json", out["content"]["wrote"])
        self.assertTrue((app / "src/content/site/site.json").is_file())

    def test_refuses_an_existing_site_folder(self) -> None:
        (self.repo / "site").mkdir()
        (self.repo / "site/site.json").write_text("{}")
        result = run("--site", str(self.repo), *SITE)
        self.assertEqual(result.returncode, 2)
        self.assertIn("new-feature-site: site/ already exists", result.stderr)
        self.assertEqual((self.repo / "site/site.json").read_text(), "{}")

    def test_force_replaces_an_existing_site_folder(self) -> None:
        (self.repo / "site").mkdir()
        (self.repo / "site/site.json").write_text(STARTER_JSON)
        (self.repo / "site/stale.txt").write_text("old")
        self.start("--force")
        self.assertFalse((self.repo / "site/stale.txt").exists())
        self.assertNotEqual((self.repo / "site/site.json").read_text(), STARTER_JSON)

    def test_force_refuses_a_site_json_the_starter_did_not_write(self) -> None:
        # content-buildr's copy, `{}`, and a schema-less output each mark a folder as someone else's.
        others = {
            "content-buildr": json.dumps({"$generated": "content-buildr", "name": "Demo"}),
            "empty": "{}",
            "not json": "nope",
            "other output": json.dumps({"$schema": json.loads(STARTER_JSON)["$schema"], "output": "elsewhere"}),
        }
        for case, text in others.items():
            with self.subTest(case=case), self.fresh_site() as site:
                (site / "site.json").write_text(text)
                result = run("--site", str(self.repo), *SITE, "--force")
                self.assertEqual(result.returncode, 2, result.stderr)
                self.assertIn("did not write", result.stderr)
                self.assertEqual((site / "site.json").read_text(), text)

    def test_force_refuses_a_folder_this_script_did_not_write(self) -> None:
        # `--source websites --force` once deleted the repo's whole websites/ folder.
        (self.repo / "websites/sites/other").mkdir(parents=True)
        (self.repo / "websites/sites/other/keep.txt").write_text("keep")
        result = run("--site", str(self.repo), *SITE, "--source", "websites", "--force")
        self.assertEqual(result.returncode, 2, result.stderr)
        self.assertIn("new-feature-site: websites/", result.stderr)
        self.assertIn("no site.json", result.stderr)
        self.assertEqual((self.repo / "websites/sites/other/keep.txt").read_text(), "keep")

    def test_force_refuses_a_folder_holding_a_git_checkout(self) -> None:
        for git in (".git", "nested/.git"):
            # Each case starts from a fresh site/, even when the one before it failed.
            with self.subTest(git=git), self.fresh_site() as site:
                (site / "site.json").write_text(STARTER_JSON)
                (site / git).mkdir(parents=True)
                (site / git / "HEAD").write_text("ref: refs/heads/main\n")
                result = run("--site", str(self.repo), *SITE, "--force")
                self.assertEqual(result.returncode, 2, result.stderr)
                self.assertIn("holds a git checkout", result.stderr)
                self.assertTrue((site / git / "HEAD").is_file())
                self.assertEqual((site / "site.json").read_text(), STARTER_JSON)

    @unittest.skipIf(os.geteuid() == 0, "root reads every folder")
    def test_force_refuses_a_folder_it_cannot_read(self) -> None:
        site = self.repo / "site"
        (site / "locked").mkdir(parents=True)
        (site / "site.json").write_text(STARTER_JSON)
        (site / "locked").chmod(0)
        try:
            result = run("--site", str(self.repo), *SITE, "--force")
        finally:
            (site / "locked").chmod(0o755)
        self.assertEqual(result.returncode, 2, result.stderr)
        self.assertIn("cannot read", result.stderr)
        self.assertEqual((site / "site.json").read_text(), STARTER_JSON)

    def test_force_refuses_a_symlinked_folder(self) -> None:
        real = self.repo / "sites/demo"
        real.mkdir(parents=True)
        (real / "site.json").write_text(STARTER_JSON)
        (self.repo / "site").symlink_to(real, target_is_directory=True)
        result = run("--site", str(self.repo), *SITE, "--force")
        self.assertEqual(result.returncode, 2, result.stderr)
        self.assertIn("is a symlink", result.stderr)
        self.assertEqual((real / "site.json").read_text(), STARTER_JSON)

    def test_force_on_an_empty_folder_writes_into_it(self) -> None:
        (self.repo / "site").mkdir()
        self.start("--force")
        self.assertTrue((self.repo / "site/site.json").is_file())

    def test_a_folder_holding_only_litter_counts_as_empty(self) -> None:
        for extra in ((), ("--force",)):
            with self.subTest(extra=extra), self.fresh_site() as site:
                (site / ".DS_Store").write_bytes(b"\0")
                (site / "__pycache__").mkdir()
                self.start(*extra)
                self.assertTrue((site / "site.json").is_file())

    def test_an_empty_site_folder_is_not_refused(self) -> None:
        (self.repo / "site").mkdir()
        self.start()

    def test_source_names_another_folder(self) -> None:
        out = self.start("--source", "sites/demo")
        self.assertTrue((self.repo / "sites/demo/site.json").is_file())
        self.assertFalse((self.repo / "site").exists())
        self.assertIn("--source sites/demo", out["next"][0])
        schema = json.loads((self.repo / "sites/demo/site.json").read_text())["$schema"]
        self.assertTrue(schema.startswith("../../websites/external/adhsdk/"), schema)

    def test_the_default_schema_path_climbs_one_level(self) -> None:
        self.start()
        schema = json.loads((self.repo / "site/site.json").read_text())["$schema"]
        self.assertTrue(schema.startswith("../websites/external/adhsdk/"), schema)

    def test_refuses_a_source_outside_the_site_folder_even_with_force(self) -> None:
        (self.repo / ".git").mkdir()
        (self.repo / ".git/HEAD").write_text("ref: refs/heads/main\n")
        outside = self.repo.parent / f"{self.repo.name}-outside"
        outside.mkdir()
        self.addCleanup(outside.rmdir)
        for bad in (".", "", "./site", "a//b", "../" + outside.name, str(outside), "/"):
            with self.subTest(source=bad):
                result = run("--site", str(self.repo), *SITE, "--source", bad, "--force")
                self.assertEqual(result.returncode, 2, result.stderr)
                self.assertIn("new-feature-site: --source", result.stderr)
        self.assertTrue((self.repo / ".git/HEAD").is_file())
        self.assertTrue(outside.is_dir())

    def test_refuses_a_source_that_escapes_through_a_symlink(self) -> None:
        outside = self.repo.parent / f"{self.repo.name}-target"
        outside.mkdir()
        (outside / "keep.txt").write_text("keep")
        self.addCleanup(lambda: (outside / "keep.txt").unlink() or outside.rmdir())
        (self.repo / "link").symlink_to(outside)
        result = run("--site", str(self.repo), *SITE, "--source", "link", "--force")
        self.assertEqual(result.returncode, 2, result.stderr)
        self.assertTrue((outside / "keep.txt").is_file())

    def test_refuses_an_id_or_domain_ending_in_a_newline(self) -> None:
        for flag, value in (("--id", "demo\n"), ("--domain", "demo.example\n")):
            with self.subTest(flag=flag):
                args = list(SITE)
                args[args.index(flag) + 1] = value
                result = run("--site", str(self.repo), *args)
                self.assertEqual(result.returncode, 2, result.stderr)
                self.assertIn(f"new-feature-site: {flag}", result.stderr)
        self.assertEqual(list(self.repo.iterdir()), [])

    def test_token_text_in_the_name_is_written_as_it_is(self) -> None:
        for name in ("See __SITE_DOMAIN__", "__SITE_FOO__"):
            with self.subTest(name=name):
                args = list(SITE)
                args[args.index("--name") + 1] = name
                result = run("--site", str(self.repo), *args, "--force")
                self.assertEqual(result.returncode, 0, result.stderr)
                home = (self.repo / APP / "src/content/site/home.json").read_text()
                self.assertIn(name, home)
                (self.repo / APP / "src/content/site/home.json").unlink()

    def test_refuses_a_target_that_is_a_file(self) -> None:
        (self.repo / "site").write_text("a file")
        target = self.repo / "rendered"
        target.write_text("a file")
        for force in ((), ("--force",)):
            with self.subTest(force=force):
                result = run("--site", str(self.repo), *SITE, *force)
                self.assertEqual(result.returncode, 2, result.stderr)
                self.assertIn("is not a directory", result.stderr)
                result = run("--render-to", str(target), *SITE, *force)
                self.assertEqual(result.returncode, 2, result.stderr)
                self.assertIn("is not a directory", result.stderr)
        self.assertEqual((self.repo / "site").read_text(), "a file")
        self.assertEqual(target.read_text(), "a file")

    def test_refuses_a_bad_id(self) -> None:
        for bad in ("Demo", "1demo", "demo_feature", "demo-", "demo--x", ""):
            result = run("--site", str(self.repo), "--id", bad, "--name", "Demo", "--domain", "demo.example", "--port", "5299")
            self.assertEqual(result.returncode, 2, bad)
            self.assertIn("--id", result.stderr, bad)
        self.assertEqual(list(self.repo.iterdir()), [])

    def test_refuses_a_bad_port_and_domain(self) -> None:
        result = run("--site", str(self.repo), "--id", "demo", "--name", "Demo", "--domain", "Not A Host", "--port", "80")
        self.assertEqual(result.returncode, 2)
        self.assertIn("--domain", result.stderr)
        self.assertIn("--port", result.stderr)
        result = run("--site", str(self.repo), "--id", "demo", "--name", "Demo", "--domain", "demo.example", "--port", "x")
        self.assertEqual(result.returncode, 2)

    def test_prints_the_owner_steps(self) -> None:
        out = self.start()
        steps = "\n".join(out["next"])
        for needle in ("assemble_site.py", "content/demo-featurewebsite/", "SiteId", "MAIN_SITE_IDS",
                       "SITE_CATEGORIES", "fleetMenuGroups", "menu-icons", "roster", ".shipr", ".sites", "Vercel"):
            self.assertIn(needle, steps)

    def test_render_to_writes_only_the_site_tree(self) -> None:
        dest = self.repo / "render"
        result = run("--render-to", str(dest), *SITE)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertTrue((dest / "site.json").is_file())
        self.assertTrue((dest / "app-routes/(demo-feature)/layout.tsx").is_file())
        self.assertEqual([p.name for p in self.repo.iterdir()], ["render"])
        self.assertFalse((dest / "src/landing.json").exists())

    def test_render_to_refuses_a_non_empty_dir_without_force(self) -> None:
        dest = self.repo / "render"
        dest.mkdir()
        (dest / "x").write_text("x")
        self.assertEqual(run("--render-to", str(dest), *SITE).returncode, 2)
        # Not a rendered tree (no site.json): --force refuses rather than deleting it.
        result = run("--render-to", str(dest), *SITE, "--force")
        self.assertEqual(result.returncode, 2, result.stderr)
        self.assertIn("no site.json", result.stderr)
        self.assertEqual((dest / "x").read_text(), "x")
        # A tree it rendered before is replaced outright.
        (dest / "x").unlink()
        self.assertEqual(run("--render-to", str(dest), *SITE).returncode, 0)
        (dest / "stale.txt").write_text("old")
        self.assertEqual(run("--render-to", str(dest), *SITE, "--force").returncode, 0)
        self.assertFalse((dest / "stale.txt").exists())
        self.assertTrue((dest / "site.json").is_file())

    def test_site_and_render_to_are_exclusive(self) -> None:
        result = run("--site", str(self.repo), "--render-to", str(self.repo / "r"), *SITE)
        self.assertEqual(result.returncode, 2)


if __name__ == "__main__":
    unittest.main()
