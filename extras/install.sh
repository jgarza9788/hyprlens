#!/bin/bash
# Wire jgarza.hyprlens into the shell: build the native plugin, enable the
# overlay plugin, add "Hyprlens" rows to the Omarchy menu (SUPER+SPACE), and
# drop an app-launcher entry. Idempotent. Does not touch hyprland.lua or
# bindings.lua: load the plugin at login with hyprpm (see the README), and add
# the key bindings from Hyprlens Settings.
set -e
here=$(cd "$(dirname "$0")" && pwd)
root=$(dirname "$here")

# 0. Requirements, checked up front so a missing tool says so plainly.
for c in make g++ pkg-config python3 hyprctl; do
  command -v "$c" >/dev/null 2>&1 || { echo "hyprlens: missing '$c'; install it and run this again." >&2; exit 1; }
done
pkg-config --exists hyprland || { echo "hyprlens: the Hyprland development files (pkg-config 'hyprland') aren't installed." >&2; exit 1; }

# 1. Build the native plugin (and load it into this session if it isn't).
make -C "$root" || { echo "hyprlens: the build failed. It needs Hyprland 0.56+ and its headers; see the output above." >&2; exit 1; }
if hyprctl plugin list 2>/dev/null | grep -q "Plugin hyprlens"; then
  # Replace the resident copy so a rebuilt (fixed) library actually takes effect.
  hyprctl plugin unload "$root/hyprlens.so" >/dev/null 2>&1 \
    || echo "hyprlens: couldn't unload the running copy; log out and back in so the fixed build takes effect." >&2
fi
hyprctl plugin load "$root/hyprlens.so" || echo "couldn't load it now; see the README"

# 2. Enable the overlay plugin so `omarchy-shell shell toggle` will summon it.
omarchy-shell shell rescanPlugins >/dev/null 2>&1 || true
if command -v omarchy >/dev/null 2>&1; then
  omarchy plugin enable jgarza.hyprlens >/dev/null 2>&1 || true
fi

# 3. App-launcher entry.
mkdir -p ~/.local/share/applications
cp "$here/jgarza-hyprlens.desktop" ~/.local/share/applications/
update-desktop-database ~/.local/share/applications 2>/dev/null || true

# 4. Omarchy menu entries: extras/menu_edit.py adds them between marker comments in the
# user extension file. It parses the JSONC (comments and strings aware), backs the file up,
# writes atomically, and leaves it alone if it isn't valid or the edit would break it.
menu=~/.config/omarchy/extensions/omarchy-menu.jsonc
mkdir -p "$(dirname "$menu")"
[[ -f $menu ]] || printf '{\n}\n' > "$menu"
case $(python3 "$here/menu_edit.py" install "$menu") in
  changed)        echo "added Hyprlens to the Omarchy menu" ;;
  unchanged)      echo "menu entries already present" ;;
  invalid)        echo "hyprlens: $menu isn't valid JSONC; left it alone. Add the menu rows by hand (see the README)." >&2 ;;
  invalid-result) echo "hyprlens: editing $menu would break it; left it alone. Add the menu rows by hand (see the README)." >&2 ;;
esac

omarchy menu refresh >/dev/null 2>&1 || true

echo "done. Open it from the Omarchy menu (SUPER+SPACE -> Hyprlens), the app launcher, or:"
echo "  hyprctl hyprlens toggle"
