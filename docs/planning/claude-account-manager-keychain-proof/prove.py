#!/usr/bin/env python3
"""Keychain proof for criterion 1.8 of the Claude account manager phase 1.

Question: can a command-line binary signed as team K2NA732JAX, built outside
any app bundle's Contents, read a data-protection keychain item in access group
K2NA732JAX.com.agenticdevelopmentstudio.stenographer that a differently built
binary wrote?

Builds writer.swift and reader.swift with swiftc into ./build, signs each
binary separately per variant, runs writer then reader, and always deletes the
scratch item (service "claude-accounts-keychain-proof") in a finally. Every
command and its output is printed. It touches no other keychain item.

    python3 prove.py
"""

from __future__ import annotations

import datetime as dt
import plistlib
import shlex
import shutil
import subprocess
import sys
from dataclasses import dataclass, field
from pathlib import Path

HERE = Path(__file__).resolve().parent
BUILD = HERE / "build"
TEAM = "K2NA732JAX"
GROUP = f"{TEAM}.com.agenticdevelopmentstudio.stenographer"
IDENTITY_NAME = "Apple Development: Michael Fullerton (585UCD342S)"
ENTITLEMENTS = HERE / "proof.entitlements"
GROUPS_ONLY = HERE / "proof-groups-only.entitlements"
PROFILE_DIRS = [
    Path.home() / "Library/Developer/Xcode/UserData/Provisioning Profiles",
    Path.home() / "Library/MobileDevice/Provisioning Profiles",
]
ERR_NOT_FOUND = "-25300"


def run(cmd: list[str], timeout: int = 30) -> subprocess.CompletedProcess:
    """Run one command, print it exactly and everything it printed."""
    print(f"$ {shlex.join(str(c) for c in cmd)}", flush=True)
    try:
        proc = subprocess.run(
            [str(c) for c in cmd], capture_output=True, text=True, timeout=timeout
        )
    except subprocess.TimeoutExpired as exc:
        out = (exc.stdout or b"").decode() if isinstance(exc.stdout, bytes) else (exc.stdout or "")
        print(out.rstrip())
        print(f"  !! TIMED OUT after {timeout}s (killed; a UI prompt may have blocked)")
        return subprocess.CompletedProcess(cmd, 124, out, "")
    text = (proc.stdout + proc.stderr).rstrip()
    if text:
        print("\n".join(f"  {line}" for line in text.splitlines()))
    rc = proc.returncode
    note = f" (killed by signal {-rc}{' = SIGKILL' if rc == -9 else ''})" if rc < 0 else ""
    print(f"  -> exit {rc}{note}", flush=True)
    return proc


def heading(text: str) -> None:
    print(f"\n{'=' * 78}\n{text}\n{'=' * 78}", flush=True)


def find_identity() -> str:
    proc = run(["security", "find-identity", "-v", "-p", "codesigning"])
    for line in proc.stdout.splitlines():
        if IDENTITY_NAME in line:
            return line.split()[1]
    sys.exit(f"identity {IDENTITY_NAME!r} not found")


def decode_profile(path: Path) -> dict:
    proc = subprocess.run(
        ["security", "cms", "-D", "-i", str(path)], capture_output=True
    )
    return plistlib.loads(proc.stdout) if proc.returncode == 0 else {}


def pick_profile() -> Path | None:
    """A macOS profile for TEAM whose keychain groups cover GROUP, unexpired."""
    print(f"$ security cms -D -i <each profile in {', '.join(map(str, PROFILE_DIRS))}>")
    now = dt.datetime.now(dt.timezone.utc)
    chosen = None
    for directory in PROFILE_DIRS:
        for path in sorted(directory.glob("*")):
            info = decode_profile(path)
            if not info:
                continue
            ents = info.get("Entitlements", {})
            groups = ents.get("keychain-access-groups", [])
            expires = info.get("ExpirationDate")
            if expires and expires.tzinfo is None:
                expires = expires.replace(tzinfo=dt.timezone.utc)
            ok = (
                TEAM in info.get("TeamIdentifier", [])
                and "OSX" in info.get("Platform", [])
                and (GROUP in groups or f"{TEAM}.*" in groups)
                and ents.get("com.apple.application-identifier") in (f"{TEAM}.*", GROUP)
                and (expires is None or expires > now)
            )
            print(
                f"  {path.name}: name={info.get('Name')!r} platform={info.get('Platform')} "
                f"app-id={ents.get('com.apple.application-identifier')} groups={groups} "
                f"expires={expires} -> {'USABLE' if ok else 'skip'}"
            )
            if ok and chosen is None:
                chosen = path
    return chosen


def swiftc(source: str, out: Path, info_plist: Path | None = None) -> None:
    out.parent.mkdir(parents=True, exist_ok=True)
    cmd = ["swiftc", "-O", HERE / source, "-o", out]
    if info_plist:
        cmd += ["-Xlinker", "-sectcreate", "-Xlinker", "__TEXT",
                "-Xlinker", "__info_plist", "-Xlinker", info_plist]
    if run(cmd, timeout=300).returncode != 0:
        sys.exit(f"build failed: {source}")


def write_info_plist(path: Path, bundle_id: str, executable: str) -> Path:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(plistlib.dumps({
        "CFBundleIdentifier": bundle_id,
        "CFBundleExecutable": executable,
        "CFBundleName": executable,
        "CFBundlePackageType": "APPL",
        "CFBundleShortVersionString": "1.0",
        "CFBundleVersion": "1",
        "LSMinimumSystemVersion": "26.0",
    }))
    return path


def sign(target: Path, identity: str, entitlements: Path | None) -> None:
    cmd = ["codesign", "--force", "--sign", identity]
    if entitlements:
        cmd += ["--entitlements", entitlements]
    cmd.append(target)
    run(cmd)


def show_signature(target: Path) -> None:
    proc = subprocess.run(
        ["codesign", "-dvv", "--entitlements", ":-", str(target)],
        capture_output=True, text=True,
    )
    print(f"$ codesign -dvv --entitlements :- {shlex.quote(str(target))}  (key lines)")
    keep = ("Identifier=", "Format=", "Authority=Apple Development", "TeamIdentifier=",
            "Signature=", "Info.plist", "flags=")
    for line in (proc.stdout + proc.stderr).splitlines():
        if line.startswith(keep) or "CodeDirectory" in line:
            print(f"  {line}")
    ents = proc.stdout.strip()
    if ents.startswith("<?xml"):
        try:
            parsed = plistlib.loads(ents.encode())
            print(f"  entitlements={parsed}")
        except Exception:  # noqa: BLE001 - diagnostic only
            pass
    else:
        print("  entitlements=(none)")


def bundle(root: Path, name: str, binary: Path, bundle_id: str,
           profile: Path | None) -> tuple[Path, Path]:
    """Wrap a built binary in NAME.app; returns (app, executable)."""
    app = root / f"{name}.app"
    if app.exists():
        shutil.rmtree(app)
    (app / "Contents/MacOS").mkdir(parents=True)
    exe = app / "Contents/MacOS" / binary.name
    shutil.copy2(binary, exe)
    write_info_plist(app / "Contents/Info.plist", bundle_id, binary.name)
    if profile:
        shutil.copy2(profile, app / "Contents/embedded.provisionprofile")
    return app, exe


def amfi_log(since: str, needle: str) -> None:
    """Short excerpt of why amfid/taskgated/the kernel refused NEEDLE."""
    cmd = ["log", "show", "--style", "compact", "--start", since, "--predicate",
           'process == "amfid" OR process == "taskgated" OR process == "taskgated-helper" '
           'OR (process == "kernel" AND eventMessage CONTAINS "AMFI")']
    print(f"$ {shlex.join(cmd)}  | grep {needle}  (first 6 lines)")
    try:
        proc = subprocess.run(cmd, capture_output=True, text=True, timeout=90)
    except subprocess.TimeoutExpired:
        print("  (log show timed out)")
        return
    lines = [ln for ln in proc.stdout.splitlines() if needle in ln]
    for ln in lines[:6]:
        print(f"  {ln[:400]}")
    if not lines:
        print("  (no matching amfid/taskgated/AMFI lines)")


def stamp() -> str:
    return dt.datetime.now().strftime("%Y-%m-%d %H:%M:%S")


@dataclass
class Variant:
    key: str
    title: str
    writer: Path
    reader: Path
    reader_invocation: Path | None = None  # e.g. a symlink outside the bundle
    expect: str = ""
    result: dict = field(default_factory=dict)


@dataclass
class Helper:
    """A known-good writer/reader pair used to seed and clean up."""
    writer: Path | None = None
    reader: Path | None = None


def exec_step(label: str, cmd: list, needle: str) -> subprocess.CompletedProcess:
    since = stamp()
    proc = run(cmd)
    if proc.returncode < 0 or proc.returncode == 124:
        amfi_log(since, needle)
    proc.label = label  # type: ignore[attr-defined]
    return proc


def summarize(proc: subprocess.CompletedProcess) -> str:
    rc = proc.returncode
    if rc == -9:
        return "SIGKILL at exec (exit 137)"
    if rc == 124:
        return "timed out (blocked)"
    if rc < 0:
        return f"killed by signal {-rc}"
    for line in (proc.stdout or "").splitlines():
        if "status=" in line and ("SecItemAdd" in line or "SecItemCopyMatching" in line):
            return line.split(": ", 1)[1]
    return f"exit {rc}"


def run_variant(v: Variant, helper: Helper) -> None:
    heading(f"VARIANT {v.key}: {v.title}")
    if v.expect:
        print(f"expectation: {v.expect}")
    for target in (v.writer, v.reader):
        app = next((p for p in target.parents if p.suffix == ".app"), None)
        show_signature(app or target)
    marker = f"written-by-{v.key}-writer-{dt.datetime.now().strftime('%H%M%S')}"
    reader_cmd = v.reader_invocation or v.reader
    try:
        w = exec_step("write", [v.writer, GROUP, marker], v.writer.name)
        v.result["writer"] = summarize(w)
        seeded = False
        if w.returncode != 0 and helper.writer and helper.writer != v.writer:
            print("-- this variant's writer did not write; seeding with the known-good "
                  "(bundled + profile) writer so the reader is still tested against a real item")
            seed_marker = f"seeded-by-known-good-writer-for-{v.key}"
            s = run([helper.writer, GROUP, seed_marker])
            seeded = s.returncode == 0
            v.result["seeded"] = summarize(s)
        r = exec_step("read", [reader_cmd, "read", GROUP], v.reader.name)
        v.result["reader"] = summarize(r)
        for line in (r.stdout or "").splitlines():
            if line.startswith("reader: value="):
                v.result["value"] = line.split("=", 1)[1]
        v.result["worked"] = w.returncode == 0 and r.returncode == 0 and marker in (r.stdout or "")
        v.result["reader_ok_on_seed"] = seeded and r.returncode == 0
    finally:
        print("-- cleanup (always)")
        run([reader_cmd, "delete", GROUP])
        if helper.reader and helper.reader != v.reader:
            run([helper.reader, "delete", GROUP])
        if helper.reader:
            c = run([helper.reader, "read", GROUP])
            v.result["after_cleanup"] = summarize(c)
            gone = ERR_NOT_FOUND in (c.stdout or "")
            print(f"-- scratch item gone after cleanup: {gone}")


def main() -> int:
    heading("SETUP")
    print(f"date: {stamp()}  group: {GROUP}")
    run(["sw_vers"])
    run(["swiftc", "--version"])
    identity = find_identity()
    run(["sh", "-c", f'security find-certificate -c "{IDENTITY_NAME}" -p | openssl x509 -noout -subject'])
    profile = pick_profile()
    print(f"chosen profile: {profile}")
    if profile:
        run(["sh", "-c", "system_profiler SPHardwareDataType 2>/dev/null | grep 'Provisioning UDID'"])

    if BUILD.exists():
        shutil.rmtree(BUILD)
    BUILD.mkdir()

    heading("BUILD (writer.swift and reader.swift are separate sources -> separate binaries)")
    plain = BUILD / "plain"
    swiftc("writer.swift", plain / "kcproof-writer")
    swiftc("reader.swift", plain / "kcproof-reader")
    infop = BUILD / "infoplist"
    w_plist = write_info_plist(infop / "writer-Info.plist",
                               "com.agenticdevelopmentstudio.stenographer.kcproof-writer",
                               "kcproof-writer")
    r_plist = write_info_plist(infop / "reader-Info.plist",
                               "com.agenticdevelopmentstudio.stenographer.kcproof-reader",
                               "kcproof-reader")
    swiftc("writer.swift", infop / "kcproof-writer", w_plist)
    swiftc("reader.swift", infop / "kcproof-reader", r_plist)
    run(["otool", "-s", "__TEXT", "__info_plist", infop / "kcproof-reader"])

    def copy(src: Path, variant: str) -> Path:
        dst = BUILD / variant / src.name
        dst.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(src, dst)
        return dst

    heading("SIGN (each binary separately)")
    variants: list[Variant] = []
    helper = Helper()

    # 3a first: the bundled pair with the profile is the reference that seeds and cleans.
    if profile:
        root = BUILD / "v3a-bundle-profile"
        root.mkdir(parents=True, exist_ok=True)
        wapp, wexe = bundle(root, "KCProofWriter", plain / "kcproof-writer",
                            "com.agenticdevelopmentstudio.stenographer.kcproof-writer", profile)
        rapp, rexe = bundle(root, "KCProofReader", plain / "kcproof-reader",
                            "com.agenticdevelopmentstudio.stenographer.kcproof-reader", profile)
        sign(wapp, identity, ENTITLEMENTS)
        sign(rapp, identity, ENTITLEMENTS)
        variants.append(Variant(
            "3a", "INSIDE A BUNDLE (comparison): each binary in its own minimal X.app/Contents/MacOS "
            "with embedded.provisionprofile (wildcard team profile), Apple Development + entitlements",
            wexe, rexe, expect="works if the profile authorizes the entitlements"))
        # 3b: same bundled reader, invoked through a symlink that lives outside any bundle
        link_dir = BUILD / "v3b-symlink" / "bin"
        link_dir.mkdir(parents=True, exist_ok=True)
        link = link_dir / "kcproof-reader"
        link.symlink_to(rexe)
        print(f"$ ln -s {shlex.quote(str(rexe))} {shlex.quote(str(link))}")
        variants.append(Variant(
            "3b", "bundled reader (3a) run through a symlink outside the bundle "
            "(like /usr/local/bin/steno -> Contents/Helpers/steno); writer = 3a writer",
            wexe, rexe, reader_invocation=link,
            expect="same as 3a: the kernel resolves the symlink to the bundled executable"))
        # 3c: bare binaries with the profile merely sitting next to them
        w3c, r3c = copy(plain / "kcproof-writer", "v3c-bare-profile-beside"), copy(plain / "kcproof-reader", "v3c-bare-profile-beside")
        shutil.copy2(profile, w3c.parent / "embedded.provisionprofile")
        print(f"$ cp {shlex.quote(str(profile))} {shlex.quote(str(w3c.parent / 'embedded.provisionprofile'))}")
        sign(w3c, identity, ENTITLEMENTS)
        sign(r3c, identity, ENTITLEMENTS)
        variants.append(Variant(
            "3c", "BARE binaries (no bundle), profile copied beside them as embedded.provisionprofile, "
            "Apple Development + entitlements", w3c, r3c,
            expect="killed at exec: a bare Mach-O has no bundle, so no profile is found"))

    w1, r1 = copy(plain / "kcproof-writer", "v1-bare-devid"), copy(plain / "kcproof-reader", "v1-bare-devid")
    sign(w1, identity, ENTITLEMENTS)
    sign(r1, identity, ENTITLEMENTS)
    variants.append(Variant(
        "1", "BARE binaries, Apple Development + full entitlements, NO provisioning profile",
        w1, r1, expect="killed at exec (restricted entitlements not backed by a profile)"))

    w2, r2 = copy(infop / "kcproof-writer", "v2-bare-devid-infoplist"), copy(infop / "kcproof-reader", "v2-bare-devid-infoplist")
    sign(w2, identity, ENTITLEMENTS)
    sign(r2, identity, ENTITLEMENTS)
    variants.append(Variant(
        "2", "BARE binaries with embedded __TEXT,__info_plist, Apple Development + full entitlements, NO profile",
        w2, r2, expect="killed at exec, as 1"))

    w5, r5 = copy(plain / "kcproof-writer", "v5-bare-devid-groups-only"), copy(plain / "kcproof-reader", "v5-bare-devid-groups-only")
    sign(w5, identity, GROUPS_ONLY)
    sign(r5, identity, GROUPS_ONLY)
    variants.append(Variant(
        "5", "BARE binaries, Apple Development + ONLY keychain-access-groups (no app id/team id), NO profile",
        w5, r5, expect="killed at exec, or -34018"))

    w4c, r4c = copy(plain / "kcproof-writer", "v4c-bare-devid-noents"), copy(plain / "kcproof-reader", "v4c-bare-devid-noents")
    sign(w4c, identity, None)
    sign(r4c, identity, None)
    variants.append(Variant(
        "4c", "control: BARE binaries, Apple Development, NO entitlements",
        w4c, r4c, expect="-34018 errSecMissingEntitlement"))

    w4a, r4a = copy(plain / "kcproof-writer", "v4a-adhoc-ents"), copy(plain / "kcproof-reader", "v4a-adhoc-ents")
    sign(w4a, "-", ENTITLEMENTS)
    sign(r4a, "-", ENTITLEMENTS)
    variants.append(Variant(
        "4a", "control: BARE binaries, ad-hoc (codesign -s -) + full entitlements",
        w4a, r4a, expect="killed at exec or -34018"))

    w4b, r4b = copy(plain / "kcproof-writer", "v4b-linker-signed"), copy(plain / "kcproof-reader", "v4b-linker-signed")
    print("(4b keeps swiftc's own output: on arm64 ld applies a linker-signed ad-hoc "
          "signature and nothing else; a truly unsigned arm64 binary cannot execute)")
    variants.append(Variant(
        "4b", "control: BARE binaries as swiftc left them (linker-signed ad-hoc, no entitlements)",
        w4b, r4b, expect="-34018 errSecMissingEntitlement"))

    if profile:
        helper.writer, helper.reader = variants[0].writer, variants[0].reader

    heading("RUN")
    for v in variants:
        if v is not variants[0] and helper.writer and not variants[0].result.get("worked"):
            # the reference did not work: no seeding/cleanup through it
            helper.writer = helper.reader = None
        run_variant(v, helper)

    heading("FINAL CHECK: scratch item gone (reader read -> -25300)")
    final_reader = helper.reader or variants[0].reader
    final = run([final_reader, "read", GROUP])
    gone = ERR_NOT_FOUND in (final.stdout or "")
    if not gone:
        run([final_reader, "delete", GROUP])
        final = run([final_reader, "read", GROUP])
        gone = ERR_NOT_FOUND in (final.stdout or "")
    print(f"scratch item gone: {gone}")

    heading("SUMMARY")
    for v in variants:
        r = v.result
        verdict = "WORKED" if r.get("worked") else "failed"
        print(f"[{v.key}] {verdict}: {v.title}")
        print(f"     writer: {r.get('writer')}")
        if "seeded" in r:
            print(f"     seeded by known-good writer: {r.get('seeded')}")
        print(f"     reader: {r.get('reader')}" + (f"  value={r['value']}" if r.get("value") else ""))
        print(f"     after cleanup: {r.get('after_cleanup')}")
    return 0 if gone else 1


if __name__ == "__main__":
    sys.exit(main())
