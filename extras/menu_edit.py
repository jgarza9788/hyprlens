#!/usr/bin/env python3
"""Add or remove the Hyprlens rows in the Omarchy menu extension file (JSONC).

    menu_edit.py install|uninstall FILE

Prints one word: changed, unchanged, invalid (FILE isn't a JSONC object, so it
was left alone) or invalid-result (the edit would have broken it, so nothing
was written). Comments and string contents are masked before any brace or comma
is looked for, so a "}" inside a comment or a value can't be mistaken for the
end of the object. The rows sit between "// >>> hyprlens >>>" and
"// <<< hyprlens <<<" markers so removal is exact; rows an older install.sh
wrote without the markers are removed by key. Writes are a backup, then a temp
file beside the target and an atomic rename (a dotfiles symlink keeps its link).
"""
import json
import os
import re
import shutil
import sys
import tempfile
import time

BEGIN = "// >>> hyprlens >>>"
END = "// <<< hyprlens <<<"
ENTRIES = [
    '"hyprlens": {"icon":"󰍉","label":"Hyprlens","aliases":["hyprlens","lens","magnifier","magnify","zoom"],'
    '"description":"Magnifying lens centered on the pointer","action":"hyprctl hyprlens toggle"}',
    '"hyprlens-settings": {"icon":"󰒓","label":"Hyprlens Settings","aliases":["hyprlens-settings","lens settings","magnifier settings"],'
    '"description":"Adjust the lens and set up its key bindings","action":"omarchy-shell hyprlens settings"}',
]
KEY = re.compile(r'^\s*"hyprlens(-settings)?"\s*:')


def masks(text):
    """Two same-length copies of text: `plain` with comments blanked (still JSON
    once parsed), and `code` which also blanks string contents. Newlines stay."""
    plain, code = list(text), list(text)
    i, n, in_str = 0, len(text), False
    while i < n:
        c = text[i]
        if in_str:
            if c == "\\" and i + 1 < n:
                code[i] = code[i + 1] = " " if text[i + 1] != "\n" else "\n"
                i += 2
                continue
            if c == '"':
                in_str = False
            elif c != "\n":
                code[i] = " "
        elif c == '"':
            in_str = True
        elif text.startswith("//", i):
            while i < n and text[i] != "\n":
                plain[i] = code[i] = " "
                i += 1
            continue
        elif text.startswith("/*", i):
            j = text.find("*/", i + 2)
            j = n if j < 0 else j + 2
            for k in range(i, j):
                if text[k] != "\n":
                    plain[k] = code[k] = " "
            i = j
            continue
        i += 1
    return "".join(plain), "".join(code)


def valid(text):
    try:
        return isinstance(json.loads(masks(text)[0]), dict)
    except ValueError:
        return False


def prev_significant(code, pos):
    """Index of the last non-blank character of `code` before pos, or None."""
    k = pos - 1
    while k >= 0 and code[k] in " \t\r\n":
        k -= 1
    return k if k >= 0 else None


def install(text):
    plain, code = masks(text)
    if any(KEY.match(line) for line in plain.split("\n")):
        return text
    close = code.rindex("}")
    prev = prev_significant(code, close)
    if prev is not None and code[prev] not in "{,":
        text = text[: prev + 1] + "," + text[prev + 1 :]
        close += 1
    head = text[:close].rstrip(" \t")
    if not head.endswith("\n"):
        head += "\n"
    rows = ["  " + e + ("," if k < len(ENTRIES) - 1 else "") for k, e in enumerate(ENTRIES)]
    block = "\n".join(["  " + BEGIN] + rows + ["  " + END]) + "\n"
    return head + block + text[close:]


def uninstall(text):
    lines = text.split("\n")
    plain, _ = masks(text)
    out, skipping = [], False
    for line, c in zip(lines, plain.split("\n")):
        if line.strip() == BEGIN:
            skipping = True
            continue
        if skipping:
            if line.strip() == END:
                skipping = False
            continue
        if KEY.match(c):
            continue
        out.append(line)
    if skipping:  # unterminated fence: leave the file alone
        return text
    text = "\n".join(out)
    _, code = masks(text)
    close = code.rindex("}")
    prev = prev_significant(code, close)
    if prev is not None and code[prev] == ",":
        text = text[:prev] + text[prev + 1 :]
    return text


def atomic_write(path, text):
    path = os.path.realpath(path)
    shutil.copy2(path, "%s.bak.hyprlens.%d" % (path, int(time.time())))
    mode = os.stat(path).st_mode & 0o7777
    fd, tmp = tempfile.mkstemp(dir=os.path.dirname(path), prefix=".hyprlens-")
    try:
        os.fchmod(fd, mode)
        with os.fdopen(fd, "w") as f:
            f.write(text)
            f.flush()
            os.fsync(f.fileno())
        os.replace(tmp, path)
    except BaseException:
        try:
            os.unlink(tmp)
        except OSError:
            pass
        raise


def main():
    if len(sys.argv) != 3 or sys.argv[1] not in ("install", "uninstall"):
        sys.exit("usage: menu_edit.py install|uninstall FILE")
    mode, path = sys.argv[1], sys.argv[2]
    with open(path) as f:
        text = f.read()
    if not valid(text):
        print("invalid")
        return
    new = install(text) if mode == "install" else uninstall(text)
    if new == text:
        print("unchanged")
        return
    if not valid(new):
        print("invalid-result")
        return
    atomic_write(path, new)
    print("changed")


if __name__ == "__main__":
    main()
