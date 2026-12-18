#!/usr/bin/env python3
"""Compose an app's scripting dictionary (`Scripting.sdef`) from the toolkit's
dictionary fragments.

    compose_sdef.py --toolkit <sdk_dir> --app-sources <dir> [<dir>...] \\
        --title "<title>" --output <path> [--sdp]
    compose_sdef.py --toolkit <sdk_dir> --fragment <path> [<path>...] \\
        --title "<title>" --output <path> [--sdp]

With `--app-sources` the dictionary is the base fragments plus the fragment of
each feature the app's composition sources construct (`scripting_features.py`);
a feature with no fragment is skipped here and reported by the coverage check.
With `--fragment` it is exactly the files given.

Merging: suites merge by code (one name per code); within the dictionary a
class or a command is defined once; class-extensions of one class within a
suite merge into one, whose properties and elements are each defined once; and
one name always has one four-character code and one code one name, separately
for classes and properties together (Cocoa's terminology shares them) and for
commands. The output is ordered the same way every run: the Standard Suite
first, then suites by name; in a suite, classes, class-extensions, commands,
then enumerations, record types and value types, each by name; each element's
own children stay in the order written. XML comments are not carried.

Exit codes: 0 composed; 1 a missing, unreadable or malformed fragment, a
clash, or an output `sdp` rejects; 2 nothing to compose.
"""
from __future__ import annotations

import argparse
import os
import shutil
import subprocess
import sys
import tempfile
import xml.etree.ElementTree as ET
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import scripting_features  # noqa: E402

XI_NS = "http://www.w3.org/2003/XInclude"
XML_NS = "http://www.w3.org/XML/1998/namespace"
NAMESPACE_PREFIXES = {XI_NS: "xi", XML_NS: "xml"}
SDP = "/usr/bin/sdp"
STANDARD_SUITE_CODE = "????"
INDENT = "    "

# Suite children, in output order; anything else comes first, as written.
KIND_ORDER = ("class", "class-extension", "command", "enumeration", "record-type", "value-type")
CLASS_LIKE = ("class", "record-type", "value-type")


class CompositionError(Exception):
    """A composition failure; `exit_code` is the CLI's exit status."""

    def __init__(self, message: str, exit_code: int = 1):
        super().__init__(message)
        self.exit_code = exit_code


# ---------------------------------------------------------------- reading


def read_fragment(path) -> ET.Element:
    """The root `<fragment>` of one file; an error naming the file (and the
    parser's line) when it is missing, unreadable, malformed or has another
    root."""
    path = Path(path)
    if not path.is_file():
        raise CompositionError(f"{path}: fragment not found")
    try:
        root = ET.parse(path).getroot()
    except ET.ParseError as error:
        line, column = error.position
        raise CompositionError(f"{path}: malformed fragment at line {line}, column {column}: {error}") from None
    except OSError as error:
        raise CompositionError(f"{path}: cannot read fragment: {error.strerror or error}") from None
    if root.tag != "fragment":
        raise CompositionError(f"{path}: line 1: root element is <{_qname(root.tag)}>, not <fragment>")
    for child in root:
        if child.tag != "suite":
            raise CompositionError(f"{path}: <fragment> may hold only <suite> elements, found <{_qname(child.tag)}>")
        if not child.get("code") or not child.get("name"):
            raise CompositionError(f"{path}: a <suite> needs both name and code")
    return root


# ---------------------------------------------------------------- merging


class _Terms:
    """One namespace of name<->code pairs, remembering where each was seen."""

    def __init__(self, label: str):
        self.label = label
        self.by_name: dict[str, tuple[str, str]] = {}
        self.by_code: dict[str, tuple[str, str]] = {}

    def add(self, name: str | None, code: str | None, source: str, what: str) -> None:
        if not name or not code:
            return
        seen = self.by_name.get(name)
        if seen and seen[0] != code:
            raise CompositionError(
                f"clash: {self.label} name {name!r} has code {seen[0]!r} in {seen[1]} but {code!r} ({what}) in {source}"
            )
        seen = self.by_code.get(code)
        if seen and seen[0] != name:
            raise CompositionError(
                f"clash: {self.label} code {code!r} names {seen[0]!r} in {seen[1]} but {name!r} ({what}) in {source}"
            )
        self.by_name.setdefault(name, (code, source))
        self.by_code.setdefault(code, (name, source))


class _Suite:
    def __init__(self, element: ET.Element, source: str):
        self.attrib = dict(element.attrib)
        self.source = source
        self.other: list[ET.Element] = []
        self.other_keys: set[bytes] = set()
        self.by_kind: dict[str, dict[str, tuple[ET.Element, str]]] = {k: {} for k in KIND_ORDER if k != "class-extension"}
        self.extensions: dict[str, _Extension] = {}


class _Extension:
    def __init__(self, element: ET.Element, source: str):
        self.extends = element.get("extends", "")
        self.attrib = dict(element.attrib)
        self.source = source
        self.cocoa: tuple[ET.Element, str] | None = None
        self.children: list[ET.Element] = []
        self.members: dict[tuple[str, str], str] = {}


def _member_key(child: ET.Element) -> tuple[str, str] | None:
    if child.tag == "property":
        return ("property", child.get("name", ""))
    if child.tag == "element":
        return ("element", child.get("type", ""))
    if child.tag == "responds-to":
        return ("responds-to", child.get("command") or child.get("name", ""))
    return None


def _merge_extension(ext: _Extension, element: ET.Element, source: str) -> None:
    for attr, value in element.attrib.items():
        if attr.startswith("cocoa") and attr in ext.attrib and ext.attrib[attr] != value:
            raise CompositionError(
                f"clash: class-extension of {ext.extends!r} attribute {attr}={ext.attrib[attr]!r} in {ext.source} "
                f"but {value!r} in {source}"
            )
        ext.attrib.setdefault(attr, value)
    for child in element:
        if child.tag == "cocoa":
            if ext.cocoa is None:
                ext.cocoa = (child, source)
            elif dict(ext.cocoa[0].attrib) != dict(child.attrib):
                raise CompositionError(
                    f"clash: class-extension of {ext.extends!r} has <cocoa {_attrs_text(ext.cocoa[0])}> in "
                    f"{ext.cocoa[1]} but <cocoa {_attrs_text(child)}> in {source}"
                )
            continue
        key = _member_key(child)
        if key is not None:
            if key in ext.members:
                raise CompositionError(
                    f"clash: {key[0]} {key[1]!r} of class-extension {ext.extends!r} is defined in "
                    f"{ext.members[key]} and in {source}"
                )
            ext.members[key] = source
        ext.children.append(child)


def _record_terms(element: ET.Element, source: str, terms: _Terms, commands: _Terms) -> None:
    """Walk one suite child, recording its class/property and command terms,
    and checking parameter codes within each command."""
    if element.tag in CLASS_LIKE:
        terms.add(element.get("name"), element.get("code"), source, element.tag)
    if element.tag in ("class", "class-extension", "record-type"):
        for child in element:
            if child.tag == "property":
                terms.add(child.get("name"), child.get("code"), source, f"property of {element.get('name') or element.get('extends')}")
    if element.tag in ("command", "event"):
        name = element.get("name")
        commands.add(name, element.get("code"), source, element.tag)
        codes: set[str] = set()
        names: set[str] = set()
        for child in element:
            if child.tag != "parameter":
                continue
            pname, pcode = child.get("name", ""), child.get("code", "")
            if pcode in codes or pname in names:
                raise CompositionError(f"clash: command {name!r} in {source} repeats parameter {pname!r} / code {pcode!r}")
            codes.add(pcode)
            names.add(pname)


def merge(parsed: list[tuple[str, ET.Element]]) -> list[_Suite]:
    """The merged suites, in output order."""
    suites: dict[str, _Suite] = {}
    defined: dict[tuple[str, str], str] = {}
    terms = _Terms("class/property")
    commands = _Terms("command")
    for source, root in parsed:
        for suite_el in root:
            code = suite_el.get("code")
            suite = suites.get(code)
            if suite is None:
                suite = suites[code] = _Suite(suite_el, source)
            elif suite.attrib.get("name") != suite_el.get("name"):
                raise CompositionError(
                    f"clash: suite code {code!r} is named {suite.attrib.get('name')!r} in {suite.source} "
                    f"but {suite_el.get('name')!r} in {source}"
                )
            for child in suite_el:
                _record_terms(child, source, terms, commands)
                if child.tag == "class-extension":
                    extends = child.get("extends", "")
                    ext = suite.extensions.get(extends)
                    if ext is None:
                        ext = suite.extensions[extends] = _Extension(child, source)
                    _merge_extension(ext, child, source)
                elif child.tag in suite.by_kind:
                    name = child.get("name", "")
                    scope = "class" if child.tag == "class" else child.tag
                    key = (scope, name)
                    if key in defined:
                        raise CompositionError(f"clash: {child.tag} {name!r} is defined in {defined[key]} and in {source}")
                    defined[key] = source
                    suite.by_kind[child.tag][name] = (child, source)
                else:
                    text = _serialize(child, 0)
                    if text not in suite.other_keys:
                        suite.other_keys.add(text)
                        suite.other.append(child)
    standard = [s for c, s in suites.items() if c == STANDARD_SUITE_CODE]
    rest = sorted((s for c, s in suites.items() if c != STANDARD_SUITE_CODE),
                  key=lambda s: (s.attrib.get("name", ""), s.attrib.get("code", "")))
    return standard + rest


# ---------------------------------------------------------------- writing


def _qname(tag: str) -> str:
    if tag.startswith("{"):
        uri, local = tag[1:].split("}", 1)
        prefix = NAMESPACE_PREFIXES.get(uri)
        if prefix is None:
            raise CompositionError(f"unsupported XML namespace {uri!r}")
        return f"{prefix}:{local}"
    return tag


def _escape_attr(value: str) -> str:
    return (value.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;").replace('"', "&quot;")
            .replace("\n", "&#10;").replace("\r", "&#13;").replace("\t", "&#9;"))


def _escape_text(value: str) -> str:
    return value.replace("&", "&amp;").replace("<", "&lt;").replace(">", "&gt;")


def _attrs_text(element_or_attrib) -> str:
    attrib = element_or_attrib.attrib if isinstance(element_or_attrib, ET.Element) else element_or_attrib
    return " ".join(f'{_qname(k)}="{_escape_attr(v)}"' for k, v in attrib.items())


def _open_tag(tag: str, attrib: dict) -> str:
    attrs = _attrs_text(attrib)
    return f"<{_qname(tag)}{' ' + attrs if attrs else ''}"


def _is_mixed(element: ET.Element) -> bool:
    if element.text and element.text.strip() and len(element):
        return True
    return any(child.tail and child.tail.strip() for child in element)


def _inline(element: ET.Element) -> str:
    """An element verbatim on one run, for mixed content (sdef's
    `<documentation><html>`)."""
    out = [_open_tag(element.tag, element.attrib)]
    if element.text is None and not len(element):
        out.append("/>")
    else:
        out.append(">")
        out.append(_escape_text(element.text or ""))
        for child in element:
            out.append(_inline(child))
            out.append(_escape_text(child.tail or ""))
        out.append(f"</{_qname(element.tag)}>")
    return "".join(out)


def _serialize(element: ET.Element, depth: int, children=None, attrib=None) -> bytes:
    return "".join(_lines(element, depth, children, attrib)).encode("utf-8")


def _lines(element: ET.Element, depth: int, children=None, attrib=None):
    pad = INDENT * depth
    attrib = element.attrib if attrib is None else attrib
    children = list(element) if children is None else children
    if children and _is_mixed(element):
        yield pad + _inline(element) + "\n"
        return
    text = (element.text or "").strip()
    head = pad + _open_tag(element.tag, attrib)
    if not children and not text:
        yield head + "/>\n"
    elif not children:
        yield head + ">" + _escape_text(text) + f"</{_qname(element.tag)}>\n"
    else:
        yield head + ">\n"
        for child in children:
            yield from _lines(child, depth + 1)
        yield pad + f"</{_qname(element.tag)}>\n"


def _suite_lines(suite: _Suite, depth: int):
    pad = INDENT * depth
    yield pad + _open_tag("suite", suite.attrib) + ">\n"
    for child in suite.other:
        yield from _lines(child, depth + 1)
    for kind in KIND_ORDER:
        if kind == "class-extension":
            for extends in sorted(suite.extensions):
                ext = suite.extensions[extends]
                kids = ([ext.cocoa[0]] if ext.cocoa else []) + ext.children
                yield from _lines(ET.Element("class-extension"), depth + 1, kids, ext.attrib)
        else:
            for name in sorted(suite.by_kind[kind]):
                yield from _lines(suite.by_kind[kind][name][0], depth + 1)
    yield pad + "</suite>\n"


def compose(fragment_paths, title: str) -> bytes:
    """The composed dictionary of exactly these fragments, as bytes. The order
    the paths are given in does not change the output."""
    paths = sorted({str(Path(p)) for p in fragment_paths})
    if not paths:
        raise CompositionError("no fragments to compose: refusing to write an empty dictionary", exit_code=2)
    parsed = [(path, read_fragment(path)) for path in paths]
    suites = merge(parsed)
    out = [
        '<?xml version="1.0" encoding="UTF-8"?>\n',
        '<!DOCTYPE dictionary SYSTEM "file://localhost/System/Library/DTDs/sdef.dtd">\n',
        f'<dictionary title="{_escape_attr(title)}" xmlns:xi="{XI_NS}">\n',
    ]
    for suite in suites:
        out.extend(_suite_lines(suite, 1))
    out.append("</dictionary>\n")
    data = "".join(out).encode("utf-8")
    try:
        ET.fromstring(data)
    except ET.ParseError as error:  # a bug here, never a fragment's fault
        raise CompositionError(f"composed dictionary does not parse: {error}") from None
    return data


def fragments_for_app(sdk_dir, app_source_dirs) -> list[str]:
    """The base fragments plus the fragment of each feature the app constructs."""
    try:
        features = scripting_features.toolkit_features(Path(sdk_dir))
        frags = scripting_features.fragments(Path(sdk_dir), features)
        factories = scripting_features.toolkit_factories(Path(sdk_dir), features)
        used = scripting_features.app_features([Path(d) for d in app_source_dirs], features, factories)
    except scripting_features.ScriptingFeaturesError as error:
        raise CompositionError(str(error)) from None
    return frags["base"] + [frags["by_feature"][f] for f in used if f in frags["by_feature"]]


def compose_for_app(sdk_dir, app_source_dirs, title: str) -> bytes:
    """The composed dictionary of one app, from its composition sources."""
    return compose(fragments_for_app(sdk_dir, app_source_dirs), title)


def validate_with_sdp(path: Path, sdp: str = SDP) -> None:
    """Run `sdp` over a composed file, generating a Scripting Bridge header into
    a temp folder; a non-zero exit is an error carrying its stderr."""
    with tempfile.TemporaryDirectory(prefix="compose_sdef_sdp_") as out_dir:
        result = subprocess.run([sdp, "-fh", "--basename", "ComposedScripting", "-o", out_dir, str(path)],
                                capture_output=True, text=True)
    if result.returncode != 0:
        raise CompositionError(f"{path}: sdp rejected the composed dictionary (exit {result.returncode}): "
                               f"{result.stderr.strip() or result.stdout.strip()}")


def write_output(data: bytes, output: Path, run_sdp: bool) -> None:
    """Write atomically (temp file beside the output, then rename), validating
    the temp file with `sdp` first when asked."""
    output = Path(output)
    output.parent.mkdir(parents=True, exist_ok=True)
    fd, temp = tempfile.mkstemp(prefix=f".{output.name}.", suffix=".sdef", dir=output.parent)
    try:
        with os.fdopen(fd, "wb") as handle:
            handle.write(data)
        if run_sdp:
            validate_with_sdp(Path(temp))
        os.chmod(temp, 0o644)
        os.replace(temp, output)
    except BaseException:
        if os.path.exists(temp):
            os.unlink(temp)
        raise


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.split("\n\n")[0])
    parser.add_argument("--toolkit", type=Path, default=None, help="the SDK folder (default: beside this script)")
    source = parser.add_mutually_exclusive_group(required=True)
    source.add_argument("--app-sources", type=Path, nargs="+", help="the app's composition folders")
    source.add_argument("--fragment", type=Path, nargs="+", help="compose exactly these fragments")
    parser.add_argument("--title", required=True, help="the dictionary's title")
    parser.add_argument("--output", type=Path, required=True, help="where to write the sdef")
    parser.add_argument("--sdp", action="store_true",
                        help=f"validate with sdp (the default when {SDP} exists; an error when it does not)")
    args = parser.parse_args(argv)
    sdk_dir = args.toolkit or scripting_features.default_sdk_dir()
    sdp_available = shutil.which(SDP) is not None or os.access(SDP, os.X_OK)
    try:
        if args.sdp and not sdp_available:
            raise CompositionError(f"--sdp given but {SDP} is not installed")
        if args.fragment is not None:
            data = compose(args.fragment, args.title)
        else:
            data = compose_for_app(sdk_dir, args.app_sources, args.title)
        write_output(data, args.output, run_sdp=args.sdp or sdp_available)
    except CompositionError as error:
        print(f"compose_sdef: {error}", file=sys.stderr)
        return error.exit_code
    print(f"compose_sdef: wrote {args.output}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
