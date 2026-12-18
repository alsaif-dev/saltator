// while the settings app waits for a new shortcut: ask the compositor to pass every key to us, so
// pressing Mod+R records "Mod+R" instead of opening the launcher. Its own file, loaded by a Loader:
// a quickshell without ShortcutInhibitor then just skips it instead of breaking the settings app.
import QtQuick
import Quickshell.Wayland

ShortcutInhibitor {
    enabled: true
}
