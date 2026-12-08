#!/usr/bin/python3
# Keeps src/i18n in step with the sources: en.json lists every string the app
# translates, and each other catalog carries the same keys, with the same
# placeholders, so a missing translation is a line in this report rather than a
# blank label on screen.
#
# Usage: scripts/i18n-sync.py [--check]
#   no argument   writes en.json and fills new keys in every catalog with the
#                 English text, so nothing is ever missing at run time
#   --check       changes nothing; exits 1 if a catalog has drifted
import json
import os
import re
import sys

root = os.path.dirname(os.path.dirname(os.path.realpath(__file__)))
source_dir = os.path.join(root, "src")
catalog_dir = os.path.join(source_dir, "i18n")

STRING = re.compile(r'\b(qsTr|tr)\s*\(\s*"((?:[^"\\]|\\.)*)"')
PLACEHOLDER = re.compile(r"%L?(?:[1-9][0-9]?|n)")


def strip_comments(code):
    """Takes out // and /* */ comments, keeping strings intact, so a string
    quoted in a comment is not mistaken for one the app translates."""
    out = []
    i = 0
    while i < len(code):
        if code.startswith("//", i):
            end = code.find("\n", i)
            i = len(code) if end < 0 else end
        elif code.startswith("/*", i):
            end = code.find("*/", i + 2)
            i = len(code) if end < 0 else end + 2
        elif code[i] == '"':
            j = i + 1
            while j < len(code) and code[j] != '"':
                j += 2 if code[j] == "\\" else 1
            out.append(code[i:j + 1])
            i = j + 1
        else:
            out.append(code[i])
            i += 1
    return "".join(out)


def unescape(text):
    return json.loads('"' + text + '"')


def strings_in_sources():
    found = {}
    for name in sorted(os.listdir(source_dir)):
        if not name.endswith((".qml", ".js", ".cpp", ".h")):
            continue
        with open(os.path.join(source_dir, name), encoding="utf-8") as f:
            code = strip_comments(f.read())
        for match in STRING.finditer(code):
            text = unescape(match.group(2))
            counted = "%n" in text
            if text in found and found[text] != counted:
                sys.exit(f"i18n-sync: {text!r} is both counted and not")
            found[text] = counted
    return found


def load(path):
    if not os.path.exists(path):
        return {}
    with open(path, encoding="utf-8") as f:
        return json.load(f)


def write(path, data):
    with open(path, "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False, indent=2, sort_keys=True)
        f.write("\n")


def plural_forms(text):
    # The English singular is the same text without the plural s, which is
    # enough for the counted strings this app has.
    one = re.sub(r"%n (\w+?)s\b", r"%n \1", text)
    return {"one": one, "other": text}


def main():
    check = "--check" in sys.argv[1:]
    used = strings_in_sources()
    problems = []

    english_path = os.path.join(catalog_dir, "en.json")
    english = load(english_path)
    for text, counted in used.items():
        value = english.get(text)
        if counted:
            if not isinstance(value, dict) or value.get("other") != text:
                problems.append(f"en.json: {text!r} is counted and needs one and other")
                english[text] = plural_forms(text)
        elif not isinstance(value, str) or value != text:
            problems.append(f"en.json: {text!r} is missing")
            english[text] = text
    for key in list(english):
        if key not in used:
            problems.append(f"en.json: {key!r} is translated but no source has it")
            del english[key]

    if not check:
        write(english_path, english)

    for name in sorted(os.listdir(catalog_dir)):
        if not name.endswith(".json") or name == "en.json":
            continue
        path = os.path.join(catalog_dir, name)
        code = name[:-5]
        catalog = load(path)
        for key in list(catalog):
            if key not in english:
                problems.append(f"{name}: {key!r} is not in en.json")
                del catalog[key]
        for key, value in english.items():
            translated = catalog.get(key)
            if translated is None:
                problems.append(f"{name}: {key!r} is not translated yet")
                catalog[key] = value
            elif isinstance(value, dict):
                if not isinstance(translated, dict) or "other" not in translated:
                    problems.append(f"{name}: {key!r} needs its plural forms")
                    catalog[key] = value
                elif sorted(PLACEHOLDER.findall(translated["other"])) != sorted(PLACEHOLDER.findall(key)):
                    problems.append(f"{name}: {key!r} has different placeholders")
            elif sorted(PLACEHOLDER.findall(translated)) != sorted(PLACEHOLDER.findall(key)):
                problems.append(f"{name}: {key!r} has different placeholders")
        if not check:
            write(path, catalog)
        else:
            missing = [key for key in english if key not in catalog]
            if missing:
                problems.append(f"{name}: {len(missing)} strings missing")

    if problems:
        print("\n".join(problems))
    print(f"{len(used)} strings in {len([n for n in os.listdir(catalog_dir) if n.endswith('.json')])} catalogs")
    return 1 if problems and check else 0


if __name__ == "__main__":
    sys.exit(main())
