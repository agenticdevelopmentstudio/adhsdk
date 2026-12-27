#!/usr/bin/env python3
"""The status server's sliding-session recipes say what the code does, and came first.

Sign-in-sticks phase 2, criterion 2.1 (and 2.4.6, 2.6.4): the auth and middleware
recipes state the amended rule (every signed-in session use re-sets the
`status_auth` cookie with Max-Age equal to the session's remaining lifetime; the
table write is throttled to under 15 days left), and the recipe commit precedes the
first status-server commit of the phase. Test names carry the case ids.
"""
from __future__ import annotations

import re
import subprocess
import tempfile
from pathlib import Path

import pytest

REPO = Path(__file__).resolve().parent.parent
SERVICE = REPO / "cookbook" / "status" / "service"
SERVER = "packages/web/packages/status-server/"
RECIPES = "cookbook/status/service/"
# adhsdk main when the rebuilt phase 2 began: the phase's commits are the ones after it.
PHASE_BASE = "72c1f2920"


def read(rel: str) -> str:
    return (SERVICE / rel).read_text(encoding="utf-8")


def flat(text: str) -> str:
    """The text with its line breaks and runs of spaces folded to one space."""
    return re.sub(r"\s+", " ", text)


def renewal_rule_stated(text: str) -> bool:
    t = flat(text)
    return (
        "under 15 days" in t
        and "30 days from now" in t
        and "Max-Age=2592000" in t
        and "token is unchanged" in t
    )


# ---- 2.1.1 to 2.1.9: the prose


def test_2_1_1_auth_md_states_the_renewal_rule() -> None:
    assert renewal_rule_stated(read("auth.md"))


def test_2_1_2_behavioral_requirements_state_renewal_and_every_use_resets_cookie() -> None:
    text = read("auth/behavioral-requirements.md")
    assert renewal_rule_stated(text)
    t = flat(text)
    assert "**session-use-resets-cookie**" in t
    assert "renewed or not" in t
    assert "remaining server lifetime" in t


@pytest.mark.parametrize("part", ["auth/privacy.md", "auth/compliance.md"])
def test_2_1_3_and_2_1_4_privacy_and_compliance_drop_the_fixed_life(part: str) -> None:
    t = flat(read(part))
    assert "fixed 30-day" not in t
    assert "refresh-rotation mechanism" not in t
    assert "sliding 30-day session" in t
    assert "remaining" in t


def test_2_1_5_vectors_cover_the_renewal() -> None:
    t = flat(read("auth/conformance-test-vectors.md"))
    row = next(line for line in read("auth/conformance-test-vectors.md").splitlines() if "status-server-auth-041" in line)
    assert "10 days" in row and "Max-Age=2592000" in row and "30 days from now" in row
    assert "session-sliding-renewal" in t


def test_2_1_6_vectors_cover_the_non_renewing_use() -> None:
    row = next(line for line in read("auth/conformance-test-vectors.md").splitlines() if "status-server-auth-042" in line)
    assert "20 days left" in row
    assert "`expires_at` unchanged" in row
    assert "Max-Age" in row and "20 days" in row
    assert "no `Set-Cookie`" not in row


def test_2_1_7_middleware_says_how_require_auth_resets_the_cookie() -> None:
    t = flat(read("middleware.md"))
    assert "**require-auth-resets-session-cookie**" in t
    assert "renewed or not" in t
    assert "setSessionCookie(c, session.token, config, sessionCookieMaxAge(session.expiresAt))" in t


def test_2_1_8_middleware_keeps_the_gate_a_port() -> None:
    t = flat(read("middleware.md"))
    assert "a host's own gate that never reports one) MUST set no cookie and behaves exactly as before" in t


@pytest.mark.parametrize("doc", ["auth.md", "middleware.md"])
def test_2_1_9_no_leftover_fixed_life_or_renewal_only_cookie(doc: str) -> None:
    t = flat(read(doc))
    # Only the current text counts: the Change History rows describe the past.
    current = t.split("## Change History")[0]
    for stale in ("renewedSession", "fixed 30-day", "Fixed `maxAge`", "resets-renewed-cookie", "no renewal due"):
        assert stale not in current, stale
    assert "MUST set no cookie" not in current.replace(
        "a host's own gate that never reports one) MUST set no cookie", ""
    )


# ---- 2.1.10 and 2.1.11: the recipe commit precedes the code


def recipe_precedes_code(repo: Path, base: str, head: str = "HEAD") -> bool:
    """True when the first commit after `base` touching the recipes is a strict
    ancestor of the first one touching the status server (none touching the server: true)."""

    def first(path: str) -> str | None:
        out = git(repo, "log", "--reverse", "--format=%H", f"{base}..{head}", "--", path).split()
        return out[0] if out else None

    code = first(SERVER)
    if code is None:
        return True
    recipe = first(RECIPES)
    if recipe is None or recipe == code:
        return False
    return subprocess.run(["git", "-C", str(repo), "merge-base", "--is-ancestor", recipe, code]).returncode == 0


def git(repo: Path, *args: str) -> str:
    return subprocess.run(["git", "-C", str(repo), *args], check=True, capture_output=True, text=True).stdout


def fixture_repo(tmp: Path, commits: list[list[str]]) -> tuple[Path, str]:
    """A repo with a base commit, then one commit per list of paths it touches."""
    git(tmp, "init", "-q")
    git(tmp, "config", "user.email", "t@t")
    git(tmp, "config", "user.name", "t")
    (tmp / "README").write_text("base")
    git(tmp, "add", "README")
    git(tmp, "commit", "-qm", "base")
    base = git(tmp, "rev-parse", "HEAD").strip()
    for n, paths in enumerate(commits):
        for rel in paths:
            f = tmp / rel / f"f{n}.txt"
            f.parent.mkdir(parents=True, exist_ok=True)
            f.write_text(str(n))
            git(tmp, "add", str(f))
        git(tmp, "commit", "-qm", f"c{n}")
    return tmp, base


def in_phase_history() -> bool:
    return (
        subprocess.run(["git", "-C", str(REPO), "cat-file", "-e", f"{PHASE_BASE}^{{commit}}"]).returncode == 0
        and subprocess.run(["git", "-C", str(REPO), "merge-base", "--is-ancestor", PHASE_BASE, "HEAD"]).returncode == 0
    )


def test_2_1_10_the_recipe_commit_is_an_ancestor_of_the_first_server_commit() -> None:
    if not in_phase_history():
        pytest.skip("the phase base is not in this checkout's history")
    assert recipe_precedes_code(REPO, PHASE_BASE)


def test_2_1_10_recipe_then_code_passes() -> None:
    with tempfile.TemporaryDirectory() as d:
        repo, base = fixture_repo(Path(d), [[RECIPES], [SERVER]])
        assert recipe_precedes_code(repo, base)


@pytest.mark.parametrize(
    "commits",
    [
        [[SERVER], [RECIPES]],  # recipe after the code
        [[RECIPES, SERVER]],  # one commit holding both
        [[SERVER]],  # no recipe commit at all
    ],
    ids=["recipe-after-code", "one-commit-both", "no-recipe"],
)
def test_2_1_11_a_late_or_shared_recipe_commit_fails_the_ordering(commits: list[list[str]]) -> None:
    with tempfile.TemporaryDirectory() as d:
        repo, base = fixture_repo(Path(d), commits)
        assert not recipe_precedes_code(repo, base)


# ---- 2.4.6 and 2.6.4


def test_2_4_6_auth_gate_test_is_unchanged_by_the_phase() -> None:
    if not in_phase_history():
        pytest.skip("the phase base is not in this checkout's history")
    diff = git(REPO, "diff", PHASE_BASE, "HEAD", "--", SERVER + "test/auth-gate.test.ts")
    assert diff == ""


@pytest.mark.parametrize("name", ["session-renewal.int.test.ts", "session-cookie.test.ts", "session-renewal-due.test.ts"])
def test_2_6_4_the_phase_tests_are_not_skipped_or_focused(name: str) -> None:
    text = (REPO / SERVER / "test" / name).read_text(encoding="utf-8")
    assert not re.search(r"\b(it|describe|test)\.(only|skip|todo)\(", text)
    assert not re.search(r"\b(xit|xdescribe|fit|fdescribe)\(", text)
