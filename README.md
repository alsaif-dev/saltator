<div align="center">

<img src="docs/logo.png" alt="saltator logo: a pixel-art saltator bird with a red beak" width="128">

# saltator

**a two-tone desktop for Wayland**

built on [Quickshell](https://quickshell.org), for [Umbriel](https://github.com/noctalia-dev/umbriel), [Hyprland](https://hyprland.org), [niri](https://github.com/YaLTeR/niri) or [sway](https://swaywm.org)

**[ignatiliya1.github.io/saltator](https://ignatiliya1.github.io/saltator/)**

![saltator recoloring itself from each wallpaper](docs/demo.gif)

![desktop](docs/desk.jpg)

</div>

saltator turns any wallpaper into a two-tone picture and colors the whole desktop from it: bar,
panels, lock screen, login screen, terminal, visualizer, notifications. Everything is square,
bordered and set in [Cozette](https://github.com/the-moonwitch/Cozette).

## What's in it

- **Bar**: workspaces, media, date, clock, tray, notifications, system stats, volume, network,
  bluetooth, pending updates (click to update in foot) and privacy markers (MIC / CAM / SCR while an
  app uses the mic, camera or shares the screen). Strip, islands or pills; top, bottom or either side;
  drag widgets around in settings.
- **Control panel** (`Super+S`): sound, screen brightness (DDC/CI), night light, Wi-Fi,
  Bluetooth, tools, power.
- **Launcher** (`Super+R`): apps with categories, calculator (`=`), commands (`>`), clipboard (`/`),
  emoji and kaomoji (`!`), color picker or a hex code to copy (`#`), Spotify (`@`, or `@@` for artists).
- **Wallpaper picker** (`Super+Shift+W`): 19 palettes or colors from the picture, duotone or original,
  animated wallpapers through mpvpaper.
- **Desktop widgets**: clock, calendar with tasks and holidays, system meters, now playing, synced
  lyrics, visualizer, activity grid, weather (now + 3 days from wttr.in, any city). Free placement, rotate and tilt: right-click the desktop → edit widgets.
- **Date popup**: click the date / clock in the bar for a year of activity as a contribution grid, either
  your PC time or any GitHub user's graph, with your picture.
- **Lock screen**, idle lock and screen-off, lock on suspend. All done in Quickshell (no hypridle /
  hyprlock).
- **Screenshots and recording**: area / screen / editor with arrows, text, pixelate, stickers; QR and
  text (OCR) from the screen; recordings with desktop audio, GIF export.
- **Notifications**: popups, history, do not disturb. The shell is the notification server. DND also
  mutes messaging apps (Telegram, Discord clients, Signal, Slack...) and system event sounds, except an
  app that is in a call; switch that off in Settings → Notifications.
- **Batteries**: the bar's battery widget covers the laptop and every wireless mouse, keyboard, gamepad
  or headset that reports a battery (UPower and Bluetooth); click it for each device's level. Also a
  desktop card. Devices that only tell their own app are asked directly: MCHOSE mice and headsets,
  keyboards on the generic "Wireless 2.4G Dongle" (36b0:3002, VIA or PMO firmware), and any headset
  [HeadsetControl](https://github.com/Sapd/HeadsetControl) knows, if it's installed. The installer adds
  a udev rule for that (only those devices' vendor channels, never a keyboard's typing); on an existing
  install run `saltator battery-access` once.
- **Settings** (`Super+,`): change any keybind by pressing the new keys (KDE-style, conflicts are caught),
  add your own shortcuts, and set pointer speed, acceleration, scrolling, key repeat and layouts.
  Umbriel only; your changes survive saltator updates.
- **Game mode** (`Super+Shift+G`): every key goes to the game except media keys.
- **Languages**: English and Russian (Settings → About → Language, or automatically from `$LANG`).
  The installer speaks both too: `L` switches, or start it with `--ru` / `--en`.
- **Fun** (Settings → Fun): glitching, haunted (the clock runs backwards, volume hits 666) or uwu / l33t /
  backwards bar text, a mood face widget, a daily upside-down half minute (every screen turns over, apps
  too: `saltator flip`), an "Activate Linux" watermark, desktop snow, rain with puddles and lightning (or
  only when wttr.in says so), seasons (petals, fireflies, leaves, Halloween bats, New Year fireworks), a
  bouncing logo, a cursor trail, a guestbook card, screensavers (pipes, stars, matrix), fake kernel panic /
  blue screen / endless update (`saltator panic`), achievements (bronze, gold and diamond pixel trophies in
  your colors), and secrets (screen filters, launcher magic words, hidden achievements) for whoever finds them.
- **Login screen**: an SDDM theme that follows your wallpaper and colors.
- **Cursor**: [Catppuccin](https://github.com/catppuccin/cursors)'s Frappé cursors; every theme change
  picks the one nearest your colors.
- **fastfetch**: a small, minimal config (your distro's small logo, OS, CPU, RAM and shell) that follows the colors too.
- **Terminal**: foot, fish and starship set up to match: a two-line prompt with git status, git and `ls`
  abbreviations, zoxide and eza, all recolored with the wallpaper. Optional; your own `foot.ini` and
  `starship.toml` are kept aside, and your `config.fish` is never touched.
  Your own `config.jsonc` is kept as `config.pre-saltator.jsonc` and comes back on uninstall.

![control panel](docs/panel.jpg)

![wallpaper picker](docs/picker.jpg)

![login screen](docs/login.jpg)

<sub>Screenshots on the classics pack: <i>The Starry Night</i> (Van Gogh), <i>The Great Wave off Kanagawa</i> (Hokusai), <i>Wanderer above the Sea of Fog</i> (Friedrich). All public domain.</sub>

## Install

### Which systems

| OS | |
|---|---|
| **Arch Linux** | supported, the main target |
| **CachyOS** | supported, what saltator is made on |
| **EndeavourOS, Garuda, ArcoLinux** | should work: same packages as Arch (untested) |
| **Manjaro** | maybe: its repos lag behind Arch, so Hyprland may be older than 0.57 or Quickshell too old |
| **Void Linux** (glibc) | new, being tested. Umbriel, niri or sway: packages from xbps, Umbriel built from source (Hyprland isn't in Void's repos) |
| **Fedora** (45+) | new, tested in a VM. Umbriel, niri or sway (no Hyprland): packages from dnf; Umbriel, awww, satty, spotify-player, wl-gammarelay-rs and mpvpaper built from source (first install ~25 min) |
| **Debian, Ubuntu, Mint, openSUSE** | not yet: the installer needs `pacman`, `xbps` or `dnf` |
| **NixOS** | no |

You also need:

- **Wayland** with [Umbriel](https://github.com/noctalia-dev/umbriel), **Hyprland 0.57+** (the Lua config), [niri](https://github.com/YaLTeR/niri) or [sway](https://swaywm.org).
  Umbriel is the main one: only there can settings rebind keys, and only there do the screen effects (upside down, filters) turn apps too.
  niri has no game mode, since it has no key modes
- **logind**: lock on suspend, reboot / power off. systemd on Arch and Fedora, elogind on Void (the installer enables it)
- on Arch, **an AUR helper** (`yay` or `paru`) for Umbriel, which isn't in the official repos

On Void the installer also does what systemd does on Arch: enables the dbus, elogind, polkit and
NetworkManager runit services (not NetworkManager if another network service runs: it tells you how
to switch), links pipewire's wireplumber + pulse config, adds you to the video / input / audio groups
and puts `~/.local/bin` on PATH in `~/.profile`. It doesn't enable SDDM by itself (that starts it at
once); it prints the command. Reboot once afterwards.

On Fedora, what isn't in Fedora's repos is built: Umbriel and mpvpaper into `/usr/local`, the Rust
tools with `cargo install` into `~/.local/bin`. Fedora's matugen is the older 3.x; saltator handles
both. A minimal Fedora (Server, Cloud) has no login screen: pick SDDM in the installer, or start
Umbriel with `start-umbriel` from a TTY.

The shell itself (QML and scripts) isn't tied to a distro. Only the installer's package step is.

### Get it

```sh
curl -fsSL https://raw.githubusercontent.com/ignatiliya1/saltator/main/install.sh | bash
```

or

```sh
git clone https://github.com/ignatiliya1/saltator
cd saltator
./install.sh
```

<div align="center">

![installer](docs/installer.png)

</div>

The installer walks through nine steps on the left (`↑↓`), you change each one with `←→`,
and the last one, **go**, shows the whole plan before anything runs:

| step | |
|---|---|
| packages | what saltator needs for your choices, what's missing, what comes from the AUR |
| compositor | Umbriel, Hyprland, niri, sway or all of them |
| config | saltator's compositor config (yours is saved first) or keep yours |
| login | the SDDM theme |
| wallpapers | 6 generated pictures and/or 16 public-domain classics, see below |
| font | Cozette, from its GitHub release |
| cursor | Catppuccin Frappé cursors into `~/.local/share/icons`, recolored with the theme (or keep yours) |
| terminal | foot + fish + starship configs, optionally fish as your login shell |
| extras | visualizer, recording, OCR, QR, night light, brightness, lyrics, music player |

AUR packages (Umbriel, a few extras) need `yay` or `paru`. Before it changes anything, the
installer makes a backup in `~/.local/share/saltator/backups/`. **Uninstall** puts your old
configs back and keeps what's yours (settings, keybinds, achievements, wallpaper, monitors) in
`~/.local/share/saltator`, so installing again later picks up where you left off. Without the TUI:
`./install.sh --install` or `./install.sh --uninstall`.

Then log in to the compositor you picked. saltator starts with it.

## Wallpapers

saltator recolors any picture, so use your own. The installer can also set you up with three packs,
straight in `~/Pictures/Wallpapers` (where the picker looks), named `saltator-*`, `classic-*` and `coast-*`:

- **generated**: 6 original pictures drawn on your machine (ridges, contours, halftone, dunes...)
- **classics**: 16 public-domain paintings and space photos, downloaded from
  [Wikimedia Commons](https://commons.wikimedia.org) at your screen's size, with a `CREDITS.md`.
  Hokusai, Van Gogh, Aivazovsky, Monet, Friedrich, Turner, Shishkin, Cole, Bierstadt, and NASA's
  Earthrise, Blue Marble, Pillars of Creation, Webb's Cosmic Cliffs and the Hubble Ultra Deep Field.
  The license is checked again at download time. The list is in `installer/classics.json`.
- **coast**: 3 photos of the Mediterranean shore (cliffs over the beach, surf on the rocks, a sunset on
  the sand), taken by saltator's author and shipped in `installer/coast`. Same license as saltator.

![classics, two-tone](docs/classics.jpg)

## Keys

`Super` is the main key. These are the Umbriel binds; Hyprland, niri and sway have the same ones.

| keys | |
|---|---|
| `Super+R` | launcher |
| `Super+S` | control panel |
| `Super+,` | settings |
| `Super+Shift+W` | wallpaper picker |
| `Super+N` | notifications |
| `Super+V` | clipboard history |
| `Super+Q` | terminal (foot) |
| `Super+B` | browser |
| `Super+E` | file manager (whichever you have: ski, Thunar, Nautilus, Dolphin, Nemo, PCManFM, or yazi / lf in foot) |
| `Super+C` | close window |
| `Super+Z` / `Super+Alt+F` | float / maximize |
| `Super+1..0`, `Super+Shift+1..0` | workspace, move window there |
| `Super+arrows`, `Super+Shift+arrows` | focus, move |
| `Super+L` | lock |
| `Super+P`, `Super+Shift+P`, `Super+Alt+P` | screenshot area / edit / full |
| `Super+Shift+S` | capture bar (screenshot or record) |
| `Super+Ctrl+R` | record an area (again to stop) |
| `Super+Shift+C` | color picker |
| `Super+Shift+T`, `Super+Alt+Q` | text / QR code from the screen |
| `Super+A`, `Super+M`, `Super+Shift+M` | visualizer, lyrics, music |
| `Super+Shift+N` / `Super+Shift+I` | night light / keep awake |
| `Super+Shift+G` | game mode |
| `Super+Shift+R` | restart the shell |
| `Super+Shift+E` | log out |

## Commands

Everything is also a command, so you can bind it anywhere:

```
saltator theme <image> [--hue teal] [--original]   recolor everything from a picture
saltator panel [sound|screen|wifi|bt|tools]        control panel
saltator launcher | wall | settings | notifs       popups
saltator lock | shot [area|full|edit] | rec | pick | ocr | qr
saltator night | awake | game | bright [+5|-5]
saltator remind 25m tea                            reminders (also: 18:30, "tmr 9")
saltator sddm install                              login screen theme
saltator on | off                                  switch to saltator / back to your old config
```

`saltator` with no arguments lists them all.

## Files

| | |
|---|---|
| `~/.config/saltator/` | the shell (QML), color generator, scripts, `settings.json` |
| `~/.local/bin/saltator` | the command |
| `~/.config/umbriel/config.saltator.toml` | Umbriel config |
| `~/.config/hypr/` | Hyprland config (Lua, Hyprland 0.57+) |
| `~/.config/niri/config.kdl`, `~/.config/sway/config` | niri and sway configs |
| `~/.config/<compositor>/saltator-local.*` | yours: monitors, input, rules. Updates never touch it |
| `~/.local/state/saltator/` | current wallpaper, palette, agenda |

## Credits

[Quickshell](https://quickshell.org) · [Umbriel](https://github.com/noctalia-dev/umbriel) ·
[Hyprland](https://hyprland.org) · [niri](https://github.com/YaLTeR/niri) · [sway](https://swaywm.org) · [Cozette](https://github.com/the-moonwitch/Cozette) ·
[awww](https://github.com/LGFae/awww) · [Catppuccin cursors](https://github.com/catppuccin/cursors) · [matugen](https://github.com/InioX/matugen) ·
[lrclib](https://lrclib.net) for lyrics. Battery protocols from
[mchose-linux](https://github.com/alexfrih/mchose-linux), [mchosectl](https://github.com/emanoelqueiroz/mchosectl)
and [Wireless-Device-Battery-Monitor](https://github.com/krisgfx9/Wireless-Device-Battery-Monitor).

MIT license.
