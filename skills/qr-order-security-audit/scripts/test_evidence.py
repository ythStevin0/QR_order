"""Summarize existing QR Order Surefire reports without emitting XML content."""

import json
import re
from datetime import datetime, timezone
from pathlib import Path
from xml.etree import ElementTree


def read_suite(path, name):
    # Only accept the local UTF-8 Surefire format. Exclude DTDs and large logs.
    with path.open("rb") as stream:
        data = stream.read(8_000_001)
    if len(data) > 8_000_000 or b"<!DOCTYPE" in data or b"\x00" in data:
        raise ValueError
    suite = ElementTree.fromstring(data.decode("utf-8-sig"))
    if suite.tag != "testsuite" or suite.get("name") != name:
        raise ValueError
    cases = suite.findall("testcase")
    if not cases or len(cases) != int(suite.attrib["tests"]):
        raise ValueError
    counts = {"passed": 0, "failures": 0, "errors": 0, "skipped": 0}
    for case in cases:
        if case.get("classname") != name:
            raise ValueError
        states = [key for tag, key in (("failure", "failures"), ("error", "errors"),
                                       ("skipped", "skipped")) if case.find(tag) is not None]
        if len(states) > 1:
            raise ValueError
        counts[states[0] if states else "passed"] += 1
    for key in ("failures", "errors", "skipped"):
        if counts[key] != int(suite.attrib[key]):
            raise ValueError
    modified = datetime.fromtimestamp(path.stat().st_mtime, timezone.utc)
    return {"modified_utc": modified.isoformat(timespec="seconds"), **counts}


def summarize(repo):
    source = repo / "backend/src/test/java"
    reports = repo / "backend/target/surefire-reports"
    suites = {}
    totals = {"passed": 0, "failures": 0, "errors": 0, "skipped": 0}
    incomplete = False
    for file in sorted((source / "com/qrorder").rglob("*.java")):
        name = ".".join(file.relative_to(source).with_suffix("").parts)
        if not re.fullmatch(r"com\.qrorder\.(?:\w+\.)*\w+(?:Test|IT)", name, re.ASCII):
            continue
        path = reports / f"TEST-{name}.xml"
        try:
            if path.resolve() != path:
                raise ValueError
            result = read_suite(path, name)
        except FileNotFoundError:
            result = {"status": "missing"}
            incomplete = True
        except (OSError, ElementTree.ParseError, ValueError, KeyError, LookupError, OverflowError):
            result = {"status": "invalid"}
            incomplete = True
        suites[name] = result
        for key in totals:
            totals[key] += result.get(key, 0)
    code = 2 if incomplete or not suites else 0
    if totals["failures"] or totals["errors"]:
        code = 1
    return {"commit_verified": False, "totals": totals, "suites": suites}, code


if __name__ == "__main__":
    summary, status = summarize(Path.cwd().resolve())
    print(json.dumps(summary, indent=2))
    raise SystemExit(status)
