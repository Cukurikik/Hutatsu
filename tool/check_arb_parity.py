#!/usr/bin/env python3
"""ARB parity / plural / RTL checker for Hutatsu l10n (B15 audit-skills).

Read-only: never edits ARB files. The English template (app_en.arb) is the
source of truth. For every other locale this verifies:

  * key parity      -- missing keys (ratcheted against the baseline),
                       extra keys not in the template (ratcheted),
                       duplicate keys inside one file (ratcheted; JSON
                       parsers silently keep the last one, so duplicates
                       hide whichever translation came first)
  * placeholders    -- ICU argument names must match the template exactly
                       (proper ICU scan: plural/select branch text such as
                       ``one{tracker}`` is NOT a placeholder)
  * plurals         -- a template plural stays a plural, ``other`` is
                       always present, category names are valid CLDR, and
                       Arabic carries all six categories
                       (zero/one/two/few/many/other)
  * hygiene         -- no empty values, ``@@locale`` matches the file
                       name, no orphan ``@key`` metadata, non-string
                       message values rejected
  * untranslated.txt-- the generated list must equal the real missing set
                       per locale (a stale list means gen-l10n was not run)
  * RTL             -- the Arabic locale file exists and is non-trivial;
                       manifest ``supportsRtl`` is pinned by the Dart gate
                       test, not here

Modes:
  (default)        fail if anything is worse than tool/arb_parity_baseline.json
                   or any non-ratcheted check fails
  --strict         fail on ANY missing/extra/duplicate key too
  --write-baseline rewrite the baseline from the current tree (refuses to
                   grow a ratchet unless --allow-grow is also given)
  --arb-dir DIR    check another directory (tests / fixtures)
  --baseline FILE  use another baseline file

Exit code 0 = pass, 1 = findings, 2 = usage/IO error.
"""
from __future__ import annotations

import argparse
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
DEFAULT_ARB_DIR = ROOT / "lib" / "l10n"
DEFAULT_BASELINE = ROOT / "tool" / "arb_parity_baseline.json"
TEMPLATE = "app_en.arb"
RTL_LOCALES = {"ar", "fa", "he", "ur"}
CLDR_CATEGORIES = {"zero", "one", "two", "few", "many", "other"}
# Categories a locale must carry when the template message is a plural.
# Arabic distinguishes all six; English one/other. Other shipped locales
# only strictly need ``other`` (several have no plural distinction at all),
# but any category they do use must be a valid CLDR name.
REQUIRED_CATEGORIES = {
    "ar": {"zero", "one", "two", "few", "many", "other"},
    "en": {"one", "other"},
}


def load_arb(path: Path) -> tuple[dict, list[str]]:
    """Load an ARB file, returning (mapping, duplicate keys)."""
    text = path.read_text(encoding="utf-8")
    pairs = json.loads(text, object_pairs_hook=lambda p: p)
    if not isinstance(pairs, list):
        raise ValueError(f"{path.name}: top level is not a JSON object")
    mapping: dict = {}
    duplicates: list[str] = []
    for key, value in pairs:
        if key in mapping and key not in duplicates:
            duplicates.append(key)
        mapping[key] = value
    return mapping, duplicates


def message_keys(mapping: dict) -> set[str]:
    return {k for k in mapping if not k.startswith("@")}


def icu_arguments(message: str) -> tuple[set[str], list[set[str]]]:
    """Return (argument names, plural category sets) for an ICU message.

    Scans braces properly: ``{count}`` is an argument, ``{count, plural,
    one{tracker} other{trackers}}`` contributes argument ``count`` plus the
    category set {one, other}; branch text is scanned recursively so a real
    nested placeholder (``other{{count} chapters}``) still counts, while a
    bare branch word (``one{tracker}``) does not.
    """
    args: set[str] = set()
    plurals: list[set[str]] = []
    i, n = 0, len(message)
    while i < n:
        if message[i] != "{":
            i += 1
            continue
        # Read a possible argument name.
        j = i + 1
        while j < n and message[j] in " \t":
            j += 1
        start = j
        while j < n and (message[j].isalnum() or message[j] == "_"):
            j += 1
        name = message[start:j]
        k = j
        while k < n and message[k] in " \t":
            k += 1
        if not name or k >= n or message[k] not in ",}":
            i += 1  # literal brace in prose, not an argument
            continue
        args.add(name)
        if message[k] == "}":
            i = k + 1
            continue
        # {name, type, ...} -- find the type word.
        k += 1
        while k < n and message[k] in " \t":
            k += 1
        tstart = k
        while k < n and (message[k].isalnum() or message[k] == "_"):
            k += 1
        kind = message[tstart:k]
        while k < n and message[k] in " \t":
            k += 1
        if k < n and message[k] == ",":
            k += 1
        if kind in ("plural", "select", "selectordinal"):
            categories: set[str] = set()
            # Parse selector{branch} pairs until the closing brace.
            while k < n:
                while k < n and message[k] in " \t":
                    k += 1
                if k < n and message[k] == "}":
                    k += 1
                    break
                sstart = k
                while k < n and message[k] not in "{ \t":
                    k += 1
                selector = message[sstart:k]
                while k < n and message[k] in " \t":
                    k += 1
                if k < n and message[k] == "{":
                    depth = 1
                    bstart = k + 1
                    k += 1
                    while k < n and depth:
                        if message[k] == "{":
                            depth += 1
                        elif message[k] == "}":
                            depth -= 1
                        k += 1
                    branch = message[bstart : k - 1]
                    sub_args, sub_plurals = icu_arguments(branch)
                    args |= sub_args
                    plurals.extend(sub_plurals)
                    if selector:
                        categories.add(selector)
                else:
                    break
            if kind in ("plural", "selectordinal"):
                plurals.append(categories)
            i = k
        else:
            # number/date/time format: skip to the matching close brace.
            depth = 1
            k += 1
            while k < n and depth:
                if message[k] == "{":
                    depth += 1
                elif message[k] == "}":
                    depth -= 1
                k += 1
            i = k
    return args, plurals


def check(arb_dir: Path) -> dict:
    """Run every check; return a structured report (no baseline applied)."""
    template_path = arb_dir / TEMPLATE
    if not template_path.exists():
        raise FileNotFoundError(f"template not found: {template_path}")
    template, template_dups = load_arb(template_path)
    template_keys = message_keys(template)

    report: dict = {
        "template_keys": len(template_keys),
        "locales": {},
        "hard_failures": [],  # never ratcheted
    }

    files = sorted(arb_dir.glob("app_*.arb"))
    for path in files:
        locale = path.name[len("app_") : -len(".arb")]
        mapping, duplicates = load_arb(path)
        keys = message_keys(mapping)
        entry = {
            "keys": len(keys),
            "missing": sorted(template_keys - keys),
            "extra": sorted(keys - template_keys),
            "duplicates": sorted(duplicates),
        }
        report["locales"][locale] = entry

        if mapping.get("@@locale") != locale:
            report["hard_failures"].append(
                f"{path.name}: @@locale is {mapping.get('@@locale')!r}, "
                f"expected {locale!r}"
            )
        for meta in mapping:
            if meta.startswith("@") and not meta.startswith("@@"):
                if meta[1:] not in mapping:
                    report["hard_failures"].append(
                        f"{path.name}: orphan metadata {meta} has no message"
                    )
        for key in sorted(keys):
            value = mapping[key]
            if not isinstance(value, str):
                report["hard_failures"].append(
                    f"{path.name}: {key} is not a string message"
                )
                continue
            if not value.strip():
                report["hard_failures"].append(f"{path.name}: {key} is empty")
            if key not in template_keys or not isinstance(template[key], str):
                continue
            want_args, want_plurals = icu_arguments(template[key])
            got_args, got_plurals = icu_arguments(value)
            if got_args != want_args:
                report["hard_failures"].append(
                    f"{path.name}: {key} placeholders {sorted(got_args)} "
                    f"!= template {sorted(want_args)}"
                )
            if want_plurals and not got_plurals:
                report["hard_failures"].append(
                    f"{path.name}: {key} lost the template plural"
                )
            for categories in got_plurals:
                invalid = {
                    c
                    for c in categories
                    if c not in CLDR_CATEGORIES and not re.fullmatch(r"=\d+", c)
                }
                if invalid:
                    report["hard_failures"].append(
                        f"{path.name}: {key} invalid plural categories "
                        f"{sorted(invalid)}"
                    )
                if "other" not in categories:
                    report["hard_failures"].append(
                        f"{path.name}: {key} plural has no 'other' branch"
                    )
                required = REQUIRED_CATEGORIES.get(locale, {"other"})
                # An exact-match selector (=1) satisfies its category.
                satisfied = set(categories)
                for exact, category in (("=0", "zero"), ("=1", "one"),
                                        ("=2", "two")):
                    if exact in categories:
                        satisfied.add(category)
                lacking = required - satisfied
                if lacking and want_plurals:
                    report["hard_failures"].append(
                        f"{path.name}: {key} plural missing categories "
                        f"{sorted(lacking)} for locale {locale}"
                    )

    # RTL: at least one right-to-left locale must ship with real content.
    rtl_present = [loc for loc in RTL_LOCALES if loc in report["locales"]]
    if not rtl_present:
        report["hard_failures"].append(
            "no RTL locale (ar/fa/he/ur) present in ARB directory"
        )
    for loc in rtl_present:
        if report["locales"][loc]["keys"] < 100:
            report["hard_failures"].append(
                f"RTL locale {loc} has only "
                f"{report['locales'][loc]['keys']} keys (stub?)"
            )

    # untranslated.txt must mirror the real missing sets.
    untranslated_path = arb_dir / "untranslated.txt"
    if untranslated_path.exists():
        try:
            listed = json.loads(untranslated_path.read_text(encoding="utf-8"))
        except (ValueError, UnicodeDecodeError) as exc:
            report["hard_failures"].append(f"untranslated.txt unparsable: {exc}")
            listed = {}
        for locale, entry in report["locales"].items():
            if locale == "en":
                continue
            if sorted(listed.get(locale, [])) != entry["missing"]:
                report["hard_failures"].append(
                    f"untranslated.txt[{locale}] is stale: lists "
                    f"{len(listed.get(locale, []))} keys, real missing set "
                    f"has {len(entry['missing'])} (rerun gen-l10n)"
                )
    return report


def baseline_of(report: dict) -> dict:
    return {
        locale: {
            "missing": len(entry["missing"]),
            "extra": entry["extra"],
            "duplicates": entry["duplicates"],
        }
        for locale, entry in sorted(report["locales"].items())
    }


def compare_baseline(report: dict, baseline: dict) -> list[str]:
    failures: list[str] = []
    current = baseline_of(report)
    for locale, entry in current.items():
        base = baseline.get(locale)
        if base is None:
            if entry["missing"] or entry["extra"] or entry["duplicates"]:
                failures.append(
                    f"{locale}: new locale not in baseline with "
                    f"{entry['missing']} missing / {len(entry['extra'])} extra / "
                    f"{len(entry['duplicates'])} duplicate keys"
                )
            continue
        if entry["missing"] > base["missing"]:
            failures.append(
                f"{locale}: missing keys grew {base['missing']} -> "
                f"{entry['missing']} (translate or consciously re-baseline)"
            )
        for key in entry["extra"]:
            if key not in base["extra"]:
                failures.append(f"{locale}: new extra key {key} not in template")
        for key in entry["duplicates"]:
            if key not in base["duplicates"]:
                failures.append(f"{locale}: new duplicate key {key}")
    return failures


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--arb-dir", type=Path, default=DEFAULT_ARB_DIR)
    parser.add_argument("--baseline", type=Path, default=DEFAULT_BASELINE)
    parser.add_argument("--strict", action="store_true")
    parser.add_argument("--write-baseline", action="store_true")
    parser.add_argument("--allow-grow", action="store_true")
    args = parser.parse_args(argv)

    try:
        report = check(args.arb_dir)
    except (OSError, ValueError) as exc:
        print(f"arb-parity: ERROR {exc}", file=sys.stderr)
        return 2

    for locale, entry in sorted(report["locales"].items()):
        print(
            f"{locale:6} keys={entry['keys']:5} "
            f"missing={len(entry['missing']):4} "
            f"extra={len(entry['extra'])} duplicates={len(entry['duplicates'])}"
        )
    print(f"template keys: {report['template_keys']}")

    if args.write_baseline:
        if report["hard_failures"]:
            print("arb-parity: refusing to baseline over hard failures:",
                  file=sys.stderr)
            for line in report["hard_failures"]:
                print(f"  {line}", file=sys.stderr)
            return 1
        new = baseline_of(report)
        if args.baseline.exists() and not args.allow_grow:
            old = json.loads(args.baseline.read_text(encoding="utf-8"))
            grown = compare_baseline(report, old)
            if grown:
                print("arb-parity: refusing to grow baseline:", file=sys.stderr)
                for line in grown:
                    print(f"  {line}", file=sys.stderr)
                return 1
        args.baseline.write_text(
            json.dumps(new, indent=2, ensure_ascii=False) + "\n",
            encoding="utf-8",
        )
        print(f"arb-parity: baseline written to {args.baseline}")
        return 0

    failures = list(report["hard_failures"])
    if args.strict:
        for locale, entry in report["locales"].items():
            if entry["missing"]:
                failures.append(
                    f"{locale}: {len(entry['missing'])} missing keys (strict)"
                )
            if entry["extra"]:
                failures.append(f"{locale}: extra keys {entry['extra']} (strict)")
            if entry["duplicates"]:
                failures.append(
                    f"{locale}: duplicate keys {entry['duplicates']} (strict)"
                )
    elif args.baseline.exists():
        baseline = json.loads(args.baseline.read_text(encoding="utf-8"))
        failures.extend(compare_baseline(report, baseline))
    else:
        failures.append(
            f"baseline {args.baseline} missing; run --write-baseline once"
        )

    if failures:
        print(f"arb-parity: FAIL ({len(failures)} findings)", file=sys.stderr)
        for line in failures:
            print(f"  {line}", file=sys.stderr)
        return 1
    print("arb-parity: PASS")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
