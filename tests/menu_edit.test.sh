#!/bin/bash
# Run: bash tests/menu_edit.test.sh
# extras/menu_edit.py against throwaway menu files: braces and commas inside
# comments and strings, empty and missing-comma objects, idempotence, round trip,
# legacy (unfenced) rows, symlinks, modes, and refusing files that aren't JSONC.
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ED="$ROOT/extras/menu_edit.py"
failed=0
ok() { if [[ $2 == 0 ]]; then echo "PASS $1"; else echo "FAIL $1"; failed=$((failed + 1)); fi; }
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
F="$TMP/menu.jsonc"

jvalid() { python3 -c '
import importlib.util, sys
s = importlib.util.spec_from_file_location("me", sys.argv[1]); m = importlib.util.module_from_spec(s); s.loader.exec_module(m)
sys.exit(0 if m.valid(open(sys.argv[2]).read()) else 1)' "$ED" "$1"; }
put() { printf '%s' "$1" > "$F"; }
same() { cmp -s "$F" <(printf '%s' "$1"); }
ed() { python3 "$ED" "$1" "$F"; }
has_both() { grep -q '"hyprlens":' "$F" && grep -q '"hyprlens-settings":' "$F"; }

EMPTY=$'{\n}\n'
put "$EMPTY"; [[ $(ed install) == changed ]]; ok "install into an empty object" $?
has_both; ok "both rows added" $?
jvalid "$F"; ok "result is valid JSONC" $?
before=$(cat "$F"); [[ $(ed install) == unchanged ]] && [[ $(cat "$F") == "$before" ]]; ok "second install changes nothing" $?
[[ $(ed uninstall) == changed ]]; ok "uninstall reports changed" $?
same "$EMPTY"; ok "install + uninstall restores the empty file byte for byte" $?

CMT=$'{\n  "pinball": {"label":"Pinball"} // a game }\n}\n'
put "$CMT"; ed install >/dev/null
jvalid "$F" && has_both && grep -q '"pinball": {"label":"Pinball"},' "$F"; ok "a } inside a trailing comment is not the closing brace" $?
ed uninstall >/dev/null; same "$CMT"; ok "round trip with a } in a comment" $?

BLK=$'{\n  /* old } entry\n     "x": 1 } */\n  "a": {"label":"A"}\n}\n'
put "$BLK"; ed install >/dev/null
jvalid "$F" && has_both; ok "a } inside a block comment is ignored" $?
ed uninstall >/dev/null; same "$BLK"; ok "round trip with a block comment" $?

STR=$'{\n  "a": {"label":"x,}","description":"}\\" , }"}\n}\n'
put "$STR"; ed install >/dev/null
jvalid "$F" && has_both && grep -q '"description":"}\\" , }"},' "$F"; ok "braces and commas inside strings are ignored" $?
ed uninstall >/dev/null; same "$STR"; ok "round trip with ,} in strings" $?

OTHER=$'{\n  "other": {"label":"hyprlens-like ,}"},\n  "zed": {"label":"Z"}\n}\n'
put "$OTHER"; ed install >/dev/null; ed uninstall >/dev/null
same "$OTHER"; ok "uninstall never touches other entries that mention the name or ,}" $?

COMMA=$'{\n  "a": {"label":"A"},\n  "b": {"label":"B"}\n}\n'
put "$COMMA"; ed install >/dev/null; jvalid "$F" && has_both; ok "missing trailing comma is added" $?
ed uninstall >/dev/null; same "$COMMA"; ok "round trip restores the comma-less last entry" $?

ONELINE='{"a":{"label":"A"}}'
put "$ONELINE"; ed install >/dev/null; jvalid "$F" && has_both; ok "single-line object handled" $?

LEGACY=$'{\n  "a": {"label":"A"},\n  "hyprlens": {"label":"old"},\n  "hyprlens-settings": {"label":"old2"}\n}\n'
put "$LEGACY"; [[ $(ed install) == unchanged ]]; ok "rows from an older install.sh count as present" $?
[[ $(ed uninstall) == changed ]] && jvalid "$F" && ! grep -q hyprlens "$F" && grep -q '"a": {"label":"A"}$' "$F"; ok "uninstall removes legacy rows and the dangling comma" $?

for bad in 'not json' '[1,2]' $'{\n  "a": 1,\n}\n' ''; do
  put "$bad"; r=$(ed install); [[ $r == invalid ]] && same "$bad"; ok "refuses (and leaves alone): ${bad//$'\n'/ }" $?
done

put "$EMPTY"; chmod 640 "$F"; ed install >/dev/null
[[ $(stat -c %a "$F") == 640 ]]; ok "file mode preserved" $?
ls "$TMP"/menu.jsonc.bak.hyprlens.* >/dev/null 2>&1; ok "a backup is made before writing" $?
[[ -z $(find "$TMP" -name '.hyprlens-*') ]]; ok "no temp files left behind" $?

mkdir -p "$TMP/dot"; put "$EMPTY"; mv "$F" "$TMP/dot/real.jsonc"; ln -s "$TMP/dot/real.jsonc" "$F"
ed install >/dev/null
[[ -L $F ]] && grep -q '"hyprlens":' "$TMP/dot/real.jsonc"; ok "a symlinked (dotfiles) menu keeps its link" $?

echo
if (( failed )); then echo "$failed failed"; exit 1; fi
echo "all passed"
