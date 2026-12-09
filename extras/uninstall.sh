#!/bin/bash
# Undo extras/install.sh for jgarza.hyprlens: unload the native plugin, remove the
# Omarchy menu rows and the launcher entry. Leaves your settings
# (~/.config/omarchy/jgarza.hyprlens) and bindings.lua alone, and says what is left.
set -e
here=$(cd "$(dirname "$0")" && pwd)
root=$(dirname "$here")

echo "unloading the native plugin"
hyprctl plugin unload "$root/hyprlens.so" >/dev/null 2>&1 || true
if command -v hyprpm >/dev/null 2>&1 && hyprpm list 2>/dev/null | sed 's/\x1b\[[0-9;]*m//g' | grep -q "Plugin hyprlens"; then
  hyprpm disable hyprlens || true
  hyprpm remove hyprlens || echo "hyprpm remove failed; run it yourself: hyprpm remove hyprlens"
fi

rm -f ~/.local/share/applications/jgarza-hyprlens.desktop
update-desktop-database ~/.local/share/applications 2>/dev/null || true

menu=~/.config/omarchy/extensions/omarchy-menu.jsonc
if [[ -f $menu ]] && grep -q '"hyprlens' "$menu"; then
  case $(python3 "$here/menu_edit.py" uninstall "$menu") in
    changed)        echo "removed the Hyprlens rows from the Omarchy menu" ;;
    invalid)        echo "hyprlens: $menu isn't valid JSONC; left it alone. Remove the \"hyprlens\" rows by hand." >&2 ;;
    invalid-result) echo "hyprlens: editing $menu would break it; left it alone. Remove the \"hyprlens\" rows by hand." >&2 ;;
  esac
fi
omarchy menu refresh >/dev/null 2>&1 || true
omarchy plugin disable jgarza.hyprlens >/dev/null 2>&1 || true

echo
echo "left in place (delete them yourself if you want):"
echo "  the hyprLens block in ~/.config/hypr/bindings.lua  (-- >>> hyprLens ... -- <<< hyprLens)"
echo "  your saved settings:  rm -r ~/.config/omarchy/jgarza.hyprlens"
echo "  the plugin itself:    omarchy plugin remove jgarza.hyprlens"
