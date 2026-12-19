"""Russian for the installer: EXACT strings, then PATTERNS (regex, replacement) for built-up ones.
install.py's T() looks things up here; anything missing stays English."""

EXACT = {
    # sidebar labels / steps
    "packages": "пакеты",
    "compositor": "композитор",
    "config": "конфиг",
    "login": "вход",
    "wallpapers": "обои",
    "font": "шрифт",
    "cursor": "курсор",
    "terminal": "терминал",
    "extras": "доп.",
    "→  go": "→  поехали",
    "READY": "ГОТОВО К УСТАНОВКЕ",
    # sidebar states
    "ok": "ок",
    "ours": "наш",
    "mine": "мой",
    "gen": "ген",
    "art": "арт",
    "yes": "да",
    "no": "нет",
    "both": "оба",
    "all": "все",
    "all": "все",
    "coast": "побережье",
    "sea": "море",
    # choices
    "saltator's": "от saltator",
    "keep mine": "оставить мой",
    "install": "установить",
    "skip": "пропустить",
    "generated": "сгенерированные",
    "classics": "классика",
    "catppuccin": "catppuccin",
    "fish + configs": "fish + конфиги",
    "configs only": "только конфиги",
    "configs": "конфиги",
    "include": "включить",
    # buttons
    "update": "обновить",
    "reinstall": "переустановить",
    "uninstall": "удалить",
    "exit": "выход",
    # option descriptions (lines joined with \n; the Russian is wrapped by hand)
    "Everything saltator runs on, for the choices on the left.\nMissing ones are installed with pacman; AUR ones with yay or paru.":
        "Всё, на чём работает saltator, под выбор слева.\nНедостающее ставится через pacman, из AUR — через yay или paru.",
    "The window manager saltator sits on. Umbriel is the main target;\nHyprland (0.57+, Lua config), niri and sway work too.":
        "Оконный менеджер, на котором живёт saltator. Главный — Umbriel;\nHyprland (0.57+, Lua-конфиг), niri и sway тоже работают.",
    "your monitors / rules: ~/.config/umbriel/saltator-local.toml": "ваши мониторы / правила: ~/.config/umbriel/saltator-local.toml",
    "your settings and keybinds from before the uninstall are back": "ваши настройки и клавиши вернулись",
    "your settings, keybinds, achievements and wallpaper from before the uninstall are back":
        "ваши настройки, клавиши, достижения и обои вернулись",
    "your settings, keybinds, achievements and wallpaper: ~/.local/share/saltator (installing again puts them back)":
        "ваши настройки, клавиши, достижения и обои: ~/.local/share/saltator (повторная установка их вернёт)",
    "Hyprland: kept your monitors.lua": "Hyprland: ваш monitors.lua оставлен",
    "Use saltator's compositor config, or leave yours alone.\nYours is saved first and comes back on uninstall.":
        "Взять конфиг композитора от saltator или не трогать ваш.\nВаш сначала сохраняется и вернётся при удалении.",
    "An SDDM theme that follows your wallpaper and colors.\nNeeds sudo once; it updates itself after that.":
        "Тема SDDM, которая следует за вашими обоями и цветами.\nНужен sudo один раз, дальше обновляется сама.",
    "generated: 6 original pictures made on your machine.\nclassics: 16 public-domain paintings and NASA photos (Hokusai,\n"
    "Van Gogh, Friedrich, Earthrise, Webb...), downloaded from Wikimedia\nCommons with a credits file.\n"
    "coast: 3 photos of the Mediterranean shore by saltator's author.\nAll go to ~/Pictures/Wallpapers.":
        "сгенерированные: 6 своих картинок, нарисованных на вашей машине.\nклассика: 16 картин и фото NASA в общественном достоянии (Хокусай,\n"
        "Ван Гог, Фридрих, Earthrise, Уэбб...), скачиваются с Wikimedia\nCommons с файлом авторов.\n"
        "побережье: 3 фото берега Средиземного моря от автора saltator.\nВсё ложится в ~/Pictures/Wallpapers.",
    "Cozette, the bitmap-style font the whole shell is set in.\nDownloaded from its GitHub release into ~/.local/share/fonts.":
        "Cozette — пиксельный шрифт, которым набрана вся оболочка.\nСкачивается из релиза на GitHub в ~/.local/share/fonts.",
    "Catppuccin's Frappé cursors (github.com/catppuccin/cursors): on every\ntheme change saltator picks the one nearest your colors. Downloaded\n"
    "into ~/.local/share/icons; your cursor setting comes back on uninstall.":
        "Курсоры Catppuccin Frappé (github.com/catppuccin/cursors): при каждой\nсмене темы saltator берёт ближайший к вашим цветам. Скачиваются\n"
        "в ~/.local/share/icons; ваш курсор вернётся при удалении.",
    "foot, fish and starship set up saltator's way, recolored with every\nwallpaper: git and ls abbreviations, a two-line prompt, zoxide, eza.\n"
    "fish + configs also makes fish your login shell (asks your password).\nYour foot.ini and starship.toml are kept as *.pre-saltator and come back\n"
    "on uninstall; your config.fish is never touched.":
        "foot, fish и starship в стиле saltator, перекрашиваются с каждыми\nобоями: сокращения для git и ls, двухстрочный промпт, zoxide, eza.\n"
        "fish + конфиги ещё делает fish оболочкой входа (спросит пароль).\nВаши foot.ini и starship.toml сохранятся как *.pre-saltator и вернутся\n"
        "при удалении; ваш config.fish не трогается.",
    "Visualizer, recording, OCR, QR codes, night light, monitor\nbrightness, synced lyrics, a terminal music player and fastfetch\n"
    "in saltator's colors (yours is kept as config.pre-saltator.jsonc).":
        "Визуализатор, запись экрана, OCR, QR-коды, ночной свет, яркость\nмонитора, синхронные тексты песен, музыкальный плеер в терминале\n"
        "и fastfetch в цветах saltator (ваш конфиг сохранится\nкак config.pre-saltator.jsonc).",
    "The window manager saltator sits on.": "Оконный менеджер, на котором живёт saltator.",
    # plan / pane
    "saltator theme": "тема saltator",
    "unchanged": "без изменений",
    "6 generated + 16 classics + 3 coast": "6 сгенерированных + 16 классических + 3 побережья",
    "3 coast photos": "3 фото побережья",
    "6 generated": "6 сгенерированных",
    "16 classics": "16 классических",
    "none": "нет",
    "cozette": "cozette",
    "skipped": "пропущено",
    "catppuccin, follows the colors": "catppuccin, под цвета",
    "yours": "ваш",
    "foot + fish + starship, fish as shell": "foot + fish + starship, fish как оболочка",
    "foot + fish + starship configs": "конфиги foot + fish + starship",
    "system": "система",
    "backups": "бэкапы",
    "←→ change   ↑↓ step   enter next": "←→ менять   ↑↓ шаг   enter дальше",
    "←→ pick   enter run": "←→ выбрать   enter запуск",
    "↑↓ step   ←→ change   tab go   L русский   q quit": "↑↓ шаг   ←→ менять   tab к запуску   L english   q выход",
    "built / downloaded": "собирается / скачивается",
    "from the AUR": "из AUR",
    "installer": "установщик",
    "not installed": "не установлен",
    # running
    "Packages": "Пакеты",
    "everything is installed": "всё уже установлено",
    "Umbriel (from source)": "Umbriel (из исходников)",
    "couldn't clone Umbriel": "не удалось склонировать Umbriel",
    "Umbriel installed to /usr/local": "Umbriel установлен в /usr/local",
    "mpvpaper (from source)": "mpvpaper (из исходников)",
    "mpvpaper didn't build; animated wallpapers won't play": "mpvpaper не собрался; живые обои не заиграют",
    "Void: services, sound, groups": "Void: службы, звук, группы",
    "pipewire: wireplumber + pulse config linked": "pipewire: конфиги wireplumber + pulse подключены",
    "your fastfetch config: ~/.config/fastfetch/config.pre-saltator.jsonc": "ваш конфиг fastfetch: ~/.config/fastfetch/config.pre-saltator.jsonc",
    "fastfetch: your old config.jsonc is back": "fastfetch: ваш старый config.jsonc вернулся",
    "Terminal": "Терминал",
    "fish is your login shell from your next login": "fish станет оболочкой входа со следующего входа",
    "your login shell is still fish; `chsh -s /bin/bash` switches back": "оболочка входа всё ещё fish; `chsh -s /bin/bash` вернёт обратно",
    "Files": "Файлы",
    "Compositor": "Композитор",
    "your Umbriel config: ~/.config/umbriel/config.pre-saltator.toml": "ваш конфиг Umbriel: ~/.config/umbriel/config.pre-saltator.toml",
    "Umbriel: kept your config.toml; saltator's is config.saltator.toml (autostart `saltator session`)":
        "Umbriel: ваш config.toml оставлен; конфиг saltator — config.saltator.toml (автозапуск `saltator session`)",
    "your keybind and mouse changes from settings are back": "ваши изменения клавиш и мыши из настроек вернулись",
    "your Hyprland config: ~/.config/hypr.pre-saltator": "ваш конфиг Hyprland: ~/.config/hypr.pre-saltator",
    "Hyprland: kept your config; saltator's is in ~/.config/saltator/hypr-example": "Hyprland: ваш конфиг оставлен; конфиг saltator в ~/.config/saltator/hypr-example",
    "Umbriel: workspace keys use --index (newer Umbriel)": "Umbriel: клавиши рабочих столов через --index (новый Umbriel)",
    "Font": "Шрифт",
    "Cozette is already installed": "Cozette уже установлен",
    "Cursor": "Курсор",
    "Catppuccin Frappé cursors are already installed": "курсоры Catppuccin Frappé уже установлены",
    "your cursor setting: ~/.icons/default/index.theme.pre-saltator": "ваша настройка курсора: ~/.icons/default/index.theme.pre-saltator",
    "the cursor follows the colors from the next theme change": "курсор подстроится под цвета со следующей смены темы",
    "cursor: your old ~/.icons/default/index.theme is back": "курсор: ваш старый ~/.icons/default/index.theme вернулся",
    "Battery access": "Доступ к батареям",
    "wireless mice / headsets / keyboards can report their battery to the bar": "беспроводные мыши / гарнитуры / клавиатуры могут показывать заряд на панели",
    "Wallpapers": "Обои",
    "Colors": "Цвета",
    "no wallpaper yet: run `saltator theme <image>` later": "обоев пока нет: потом запустите `saltator theme <картинка>`",
    "Login screen": "Экран входа",
    "sddm isn't installed, skipped": "sddm не установлен, пропускаю",
    "sddm isn't your display manager yet: sudo systemctl enable sddm (after disabling the current one)":
        "sddm пока не ваш менеджер входа: sudo systemctl enable sddm (отключив текущий)",
    "reboot once (services, groups), then pick Umbriel in your login screen or run start-umbriel on a tty":
        "перезагрузитесь один раз (службы, группы), потом выберите Umbriel на экране входа или запустите start-umbriel в tty",
    "in a running session: `saltator on` switches to it now (or log out and back in)":
        "в текущей сессии: `saltator on` переключит сразу (или выйдите и войдите снова)",
    "Reboot now? Groups, services and the login session take effect after it": "Перезагрузить сейчас? Группы, службы и сессия входа заработают после неё",
    "ok, reboot when you're ready": "ок, перезагрузитесь, когда будете готовы",
    "couldn't reboot from here: run `sudo reboot`": "отсюда перезагрузить не вышло: запустите `sudo reboot`",
    "Uninstall": "Удаление",
    "Umbriel: your old config.toml is back": "Umbriel: ваш старый config.toml вернулся",
    "Hyprland: your old ~/.config/hypr is back": "Hyprland: ваш старый ~/.config/hypr вернулся",
    "your settings: ~/.local/share/saltator/settings.json": "ваши настройки: ~/.local/share/saltator/settings.json",
    "Removed. Packages, fonts and wallpapers stay; backups in ~/.local/share/saltator/backups":
        "Удалено. Пакеты, шрифты и обои остаются; бэкапы в ~/.local/share/saltator/backups",
    "press Enter to go back": "нажмите Enter, чтобы вернуться",
    "Reinstall: wipe ~/.config/saltator (settings.json is kept) and install again?":
        "Переустановить: стереть ~/.config/saltator (settings.json сохранится) и поставить заново?",
    "Remove saltator (configs, commands, login theme) and put your old configs back?":
        "Удалить saltator (конфиги, команды, тему входа) и вернуть ваши старые конфиги?",
    "stopped": "остановлено",
    "shell language: Russian": "язык оболочки: русский",
}

PATTERNS = [
    (r"^installed v(.+)$", r"установлен v\1"),
    (r"^(\d+) needed, (\d+) to install$", r"нужно \1, поставить \2"),
    (r"^(.+), your config kept$", r"\1, ваш конфиг оставлен"),
    (r"^  (\d+)/(\d+) installed$", r"  установлено \1/\2"),
    (r"^\+ to install   \* (.+)$", None),   # built in install.py from two parts
    (r"^Everything saltator runs on, for the choices on the left\.\nMissing ones are installed with (\S+); what the repos lack \(\*\) is built\n"
     r"from source \(Umbriel ~5 min into /usr/local, Rust tools into ~/\.local\)\.$",
     "Всё, на чём работает saltator, под выбор слева.\nНедостающее ставится через \\1; чего нет в репозиториях (*), собирается\n"
     "из исходников (Umbriel ~5 мин в /usr/local, Rust-утилиты в ~/.local)."),
    (r"^The window manager saltator sits on\. Umbriel is the main target;\nniri and sway work too\. No Hyprland: it isn't in (\S+)'s official repos\.$",
     "Оконный менеджер, на котором живёт saltator. Главный — Umbriel;\nniri и sway тоже работают. Hyprland нет: его нет в официальных репозиториях \\1."),
    (r"^kept your autostart: (.+)$", r"автозапуск оставлен: \1"),
    (r"^(niri|sway): your monitors moved to (.+)$", r"\1: ваши мониторы перенесены в \2"),
    (r"^(niri|sway): your (.+) is back$", r"\1: ваш \2 вернулся"),
    (r"^your (niri|sway) config: (.+)$", r"ваш конфиг \1: \2"),
    (r"^(niri|sway): kept your (\S+); saltator's is (\S+) \(autostart `saltator session`\)$",
     r"\1: ваш \2 оставлен; конфиг saltator — \3 (автозапуск `saltator session`)"),
    (r"^backup: (.+)$", r"бэкап: \1"),
    (r"^building from the AUR with (\S+): (.+)$", r"собираю из AUR через \1: \2"),
    (r"^no AUR helper \(yay / paru\) found; install these yourself: (.+)$", r"нет помощника AUR (yay / paru); поставьте сами: \1"),
    (r"^Packages \((.+)\)$", r"Пакеты (\1)"),
    (r"^not in your (\S+) repos \(skipped\): (.+)$", r"нет в репозиториях \1 (пропущено): \2"),
    (r"^Umbriel didn't build; output above, sources in (.+)$", r"Umbriel не собрался; вывод выше, исходники в \1"),
    (r"^sptlrx (.*) -> ~/\.local/bin$", r"sptlrx \1 -> ~/.local/bin"),
    (r"^couldn't get sptlrx \((.*)\); synced lyrics in the terminal won't work$", r"не удалось скачать sptlrx (\1); тексты песен в терминале не заработают"),
    (r"^couldn't get starship \((.*)\); fish keeps its own prompt$", r"не удалось скачать starship (\1); у fish останется свой промпт"),
    (r"^(.+) \(cargo\)$", r"\1 (cargo)"),
    (r"^(.+) didn't build; output above$", r"\1 не собрался; вывод выше"),
    (r"^no runit service (.+)$", r"нет службы runit \1"),
    (r"^service (.+) enabled$", r"служба \1 включена"),
    (r"^the bar's wifi panel needs NetworkManager; you use (.+)\. To switch:$", r"wi-fi на панели нужен NetworkManager; у вас \1. Чтобы переключиться:"),
    (r"^groups: (.+) \(log out and in\)$", r"группы: \1 (выйдите и войдите)"),
    (r"^your (\S+): (.+)$", r"ваш \1: \2"),
    (r"^your (\S+) is back$", r"ваш \1 вернулся"),
    (r"^couldn't change your shell; `chsh -s (.+)` does it$", r"не удалось сменить оболочку; это сделает `chsh -s \1`"),
    (r"^~/\.local/bin on PATH in ~/\.profile( and fish)?$", r"~/.local/bin в PATH через ~/.profile\1"),
    (r"^downloading (\d+) Catppuccin Frappé cursors \(~1\.3 MB each\)$", r"скачиваю курсоры Catppuccin Frappé: \1 (~1.3 МБ каждый)"),
    (r"^downloading (.+)$", r"скачиваю \1"),
    (r"^couldn't download Cozette \((.*)\); the shell falls back to another font$", r"не удалось скачать Cozette (\1); оболочка возьмёт другой шрифт"),
    (r"^couldn't get (.+?) \((.*)\)$", r"не удалось скачать \1 (\2)"),
    (r"^moved (\d+) files from ~/Pictures/Wallpapers/saltator up to ~/Pictures/Wallpapers$", r"перенесено файлов из ~/Pictures/Wallpapers/saltator в ~/Pictures/Wallpapers: \1"),
    (r"^(\d+) saltator wallpapers in ~/Pictures/Wallpapers$", r"обоев saltator в ~/Pictures/Wallpapers: \1"),
    (r"^skipped (.+): license is now (.+)$", r"пропущено \1: лицензия теперь \2"),
    (r"^couldn't get (.+): (.+)$", r"не удалось скачать \1: \2"),
    (r"^sddm isn't your login screen yet: (.+)$", r"sddm пока не ваш экран входа: \1"),
    (r"^Done in (\d+)s$", r"Готово за \1 с"),
    (r"^log in to (.+): saltator starts with it\.  Keys: Super\+R launcher, Super\+S panel, Super\+, settings$",
     r"войдите в \1: saltator запустится вместе с ним.  Клавиши: Super+R запуск, Super+S панель, Super+, настройки"),
]
PATTERNS = [p for p in PATTERNS if p[1] is not None]
