// saltator site: palettes (saltator's real colors for its presets, from gen.py), the duotone filter,
// cards rendered from the arrays below, English / Russian
{
const PAL = {"violet":{"dark":{"bg":"#151218","bg_alt":"#2c292f","outer":"#0f0d12","mid":"#cec2db","dim":"#958e99","fg":"#d5bbfc","bright":"#ecdcff","text":"#e7e0e8"},"light":{"bg":"#fef7ff","bg_alt":"#ede6ee","outer":"#ded8e0","mid":"#635b70","dim":"#7b757f","fg":"#69548d","bright":"#240e45","text":"#1d1a20"},"wall":["#271347","#C7B6E2","#F7F5FA"]},"wine":{"dark":{"bg":"#191113","bg_alt":"#31282a","outer":"#140c0e","mid":"#e3bdc5","dim":"#9e8c90","fg":"#ffb1c5","bright":"#ffd9e1","text":"#efdfe1"},"light":{"bg":"#fff8f8","bg_alt":"#f5e4e7","outer":"#e6d6d8","mid":"#74565e","dim":"#847376","fg":"#8c4a5e","bright":"#3a071b","text":"#22191b"},"wall":["#431720","#E4BBC4","#FBF7F8"]},"denim":{"dark":{"bg":"#111318","bg_alt":"#282a2f","outer":"#0c0e13","mid":"#bec6dc","dim":"#8e9099","fg":"#abc7ff","bright":"#d7e3ff","text":"#e2e2e9"},"light":{"bg":"#f9f9ff","bg_alt":"#e7e8ee","outer":"#d9d9e0","mid":"#565e71","dim":"#74777f","fg":"#425e91","bright":"#001b3f","text":"#191c20"},"wall":["#172742","#B9C7E2","#F4F6FA"]},"moss":{"dark":{"bg":"#11140e","bg_alt":"#282b24","outer":"#0c0f09","mid":"#bdcbaf","dim":"#8e9286","fg":"#abd290","bright":"#c6eeaa","text":"#e1e4d9"},"light":{"bg":"#f8faf0","bg_alt":"#e7e9df","outer":"#d9dbd1","mid":"#56624b","dim":"#74796d","fg":"#456731","bright":"#092100","text":"#191d16"},"wall":["#13220e","#788565","#c3c7c2"]},"sand":{"dark":{"bg":"#17130b","bg_alt":"#2f2921","outer":"#120e07","mid":"#dac3a0","dim":"#9a8f80","fg":"#eec06d","bright":"#ffdea8","text":"#ece1d4"},"light":{"bg":"#fff8f3","bg_alt":"#f2e7d9","outer":"#e3d8cc","mid":"#6d5c3f","dim":"#807667","fg":"#7b580c","bright":"#271900","text":"#201b13"},"wall":["#2b1e12","#C8B699","#EAD6B5"]},"mint":{"dark":{"bg":"#0f1512","bg_alt":"#252b29","outer":"#090f0d","mid":"#b2ccc2","dim":"#89938e","fg":"#86d6be","bright":"#a2f2d9","text":"#dee4e0"},"light":{"bg":"#f5fbf6","bg_alt":"#e3eae5","outer":"#d5dbd7","mid":"#4b635b","dim":"#6f7975","fg":"#0f6b57","bright":"#002019","text":"#171d1b"},"wall":["#194133","#B7E1D3","#F5FAF8"]},"peach":{"dark":{"bg":"#19120d","bg_alt":"#312823","outer":"#140d08","mid":"#e5bfa9","dim":"#9f8d83","fg":"#ffb688","bright":"#ffdbc7","text":"#f0dfd7"},"light":{"bg":"#fff8f5","bg_alt":"#f6e5dc","outer":"#e7d7ce","mid":"#755846","dim":"#84746a","fg":"#8b4f25","bright":"#311300","text":"#221a15"},"wall":["#482612","#E1C6B7","#FAF7F5"]},"sky":{"dark":{"bg":"#0f1416","bg_alt":"#252b2d","outer":"#090f11","mid":"#b2cbd3","dim":"#899295","fg":"#85d1e8","bright":"#afecff","text":"#dee3e6"},"light":{"bg":"#f5fafc","bg_alt":"#e4e9eb","outer":"#d6dbdd","mid":"#4b6269","dim":"#70787c","fg":"#00687b","bright":"#001f27","text":"#171c1e"},"wall":["#143945","#B7D7E1","#F5F9FA"]},"ash":{"dark":{"bg":"#161618","bg_alt":"#1d1e20","outer":"#0e0f10","mid":"#7D8087","dim":"#636874","fg":"#ADAFB3","bright":"#c1c3c8","text":"#ADAFB3"},"light":{"bg":"#c1c3c8","bg_alt":"#ADAFB3","outer":"#9D9FA4","mid":"#4b4d51","dim":"#636874","fg":"#1d1e20","bright":"#111213","text":"#1d1e20"},"wall":["#202123","#8D9096","#c1c3c8"]}};

// ---- English -> Russian (the page is written in English; data-t elements and the arrays switch)
const RU = {
  "look": "вид", "runs on": "где работает", "inside": "внутри", "install": "установка",
  "a two-tone desktop that recolors itself from your wallpaper": "двухцветный рабочий стол, который перекрашивается под ваши обои",
  "copy": "копировать", "copied": "скопировано", "get started": "начать", "source on github": "код на github",
  "stuck or have a question?": "застряли или есть вопрос?", "open an issue": "откройте issue",
  "THE DESKTOP": "РАБОЧИЙ СТОЛ", "dark": "тёмная", "light": "светлая",
  "pick a palette: this page recolors itself the way saltator does, from the duotone picture to every border and letter. these are saltator's real colors for its presets.":
    "выберите палитру: страница перекрашивается так же, как saltator, от двухцветной картинки до каждой рамки и буквы. это настоящие цвета saltator для его пресетов.",
  "RUNS ON": "РАБОТАЕТ НА", "COMPOSITORS": "КОМПОЗИТОРЫ", "WHAT'S INSIDE": "ЧТО ВНУТРИ", "SCREENS": "ЭКРАНЫ", "INSTALL": "УСТАНОВКА",
  "one line": "одной строкой", "or from a clone": "или из клона",
  "The installer backs up your configs first. Uninstall puts them back.": "Установщик сначала сохраняет ваши конфиги. Удаление возвращает их обратно.",
  "nine steps, then go": "девять шагов, потом go",
  "docs": "документация", "commands": "команды", "files": "файлы", "project": "проект", "issues": "issues",
  "MIT license": "лицензия MIT", "made with": "сделано на", "a desktop that jumps to your colors": "рабочий стол, который прыгает в ваши цвета",
  // distros / compositors
  "supported": "поддерживается", "made on it": "сделан на нём", "new": "новое", "should work": "должно работать",
  "the main target": "основная цель", "what saltator is made on": "на нём делается saltator",
  "Umbriel only, built from source": "только Umbriel, собирается из исходников",
  "45+, Umbriel only, first install ~25 min": "45+, только Umbriel, первая установка ~25 мин",
  "EndeavourOS, Garuda: same packages as Arch, untested": "EndeavourOS, Garuda: те же пакеты, что в Arch, не проверялось",
  "the main one: settings can rebind every key": "основной: в настройках можно переназначить любую клавишу",
  "0.57+, the Lua config": "0.57+, Lua-конфиг",
  "scrolling columns; game mode isn't there (no key modes)": "прокручиваемые колонки; без игрового режима (нет режимов клавиш)",
  "i3-style tiling, game mode included": "тайлинг как в i3, игровой режим есть",
  "Umbriel, niri or sway, built from source": "Umbriel, niri или sway; Umbriel собирается из исходников",
  "45+, Umbriel, niri or sway, first install ~25 min": "45+, Umbriel, niri или sway, первая установка ~25 мин",
  "any of them, or all": "любой из них или все",
  // features
  "Bar": "Бар", "Control panel": "Панель управления", "Launcher": "Лаунчер", "Wallpapers": "Обои",
  "Desktop cards": "Карточки на столе", "Lock screen": "Экран блокировки", "Screenshots": "Скриншоты",
  "Notifications": "Уведомления", "Batteries": "Батареи", "Settings": "Настройки", "Fun": "Веселье", "Everywhere": "Везде",
  "workspaces, media, clock, tray, stats, updates, privacy markers. strip, islands or pills, any edge.":
    "рабочие столы, медиа, часы, трей, нагрузка, обновления, значки приватности. полоса, острова или таблетки, у любого края.",
  "sound, brightness, night light, wifi, bluetooth, tools, power.": "звук, яркость, ночной свет, wifi, bluetooth, инструменты, питание.",
  "apps, = calculator, > commands, / clipboard, ! emoji, # colors.": "приложения, = калькулятор, > команды, / буфер, ! эмодзи, # цвета.",
  "19 palettes or the picture's own colors, duotone or original, animated too.": "19 палитр или цвета самой картинки, двухцветно или как есть, живые тоже.",
  "clock, calendar with tasks, meters, now playing, lyrics, visualizer, weather, activity.":
    "часы, календарь с задачами, нагрузка, музыка, текст песни, визуализатор, погода, активность.",
  "idle lock and screen-off, all in Quickshell.": "блокировка и выключение экрана по простою, всё в Quickshell.",
  "area, screen, editor with arrows and stickers, OCR, QR, recordings, GIFs.": "область, экран, редактор со стрелками и стикерами, OCR, QR, запись, GIF.",
  "the shell is the server. DND also mutes chat apps, except calls.": "шелл сам сервер уведомлений. DND глушит и мессенджеры, кроме звонков.",
  "laptop, mice, keyboards, headsets, gamepads, even ones that only talk to their own app.":
    "ноутбук, мыши, клавиатуры, гарнитуры, геймпады, даже те, что говорят только со своим приложением.",
  "rebind any key by pressing it, layouts, pointer, light or dark mode, English and Russian.":
    "переназначение клавиш нажатием, раскладки, мышь, светлая или тёмная тема, английский и русский.",
  "rain, snow, seasons, screensavers, pranks, pixel trophies and secrets.": "дождь, снег, времена года, заставки, пранки, пиксельные трофеи и секреты.",
  "terminal, fish prompt, fastfetch, cursor, login screen and apps follow the colors.":
    "терминал, промпт fish, fastfetch, курсор, экран входа и приложения следуют цветам.",
  // screens + steps
  "control panel: sound, screen, wifi, bluetooth, tools": "панель управления: звук, экран, wifi, bluetooth, инструменты",
  "wallpaper picker with live duotone preview": "выбор обоев с живым двухцветным превью",
  "login screen (SDDM) in the same colors": "экран входа (SDDM) в тех же цветах",
  "the installer": "установщик",
  "packages": "пакеты", "compositor": "композитор", "config": "конфиг", "login": "вход", "wallpapers": "обои",
  "font": "шрифт", "cursor": "курсор", "terminal": "терминал", "extras": "дополнительно",
  "what's missing for your choices": "чего не хватает для выбранного", "Umbriel, Hyprland or both": "Umbriel, Hyprland или оба",
  "saltator's, yours is saved first": "от saltator, ваш сохраняется", "the SDDM theme": "тема SDDM",
  "generated, classics, coast": "сгенерированные, классика, побережье", "Cozette": "Cozette",
  "Catppuccin, recolored": "Catppuccin, перекрашенный", "foot + fish + starship": "foot + fish + starship",
  "visualizer, OCR, recording, music...": "визуализатор, OCR, запись, музыка...",
};
let lang = "en";
const t = s => lang === "ru" ? (RU[s] ?? s) : s;

const distros = [
  ["Arch Linux", "supported", "the main target"],
  ["CachyOS", "made on it", "what saltator is made on"],
  ["Void Linux", "new", "Umbriel, niri or sway, built from source"],
  ["Fedora", "new", "45+, Umbriel, niri or sway, first install ~25 min"],
  ["Arch-based", "should work", "EndeavourOS, Garuda: same packages as Arch, untested"],
];
const comps = [
  ["Umbriel", "https://github.com/noctalia-dev/umbriel", "the main one: settings can rebind every key"],
  ["Hyprland", "https://hyprland.org", "0.57+, the Lua config"],
  ["niri", "https://github.com/YaLTeR/niri", "scrolling columns; game mode isn't there (no key modes)"],
  ["sway", "https://swaywm.org", "i3-style tiling, game mode included"],
];
const features = [
  ["Bar", "", "workspaces, media, clock, tray, stats, updates, privacy markers. strip, islands or pills, any edge."],
  ["Control panel", "super+s", "sound, brightness, night light, wifi, bluetooth, tools, power."],
  ["Launcher", "super+r", "apps, = calculator, > commands, / clipboard, ! emoji, # colors."],
  ["Wallpapers", "super+shift+w", "19 palettes or the picture's own colors, duotone or original, animated too."],
  ["Desktop cards", "", "clock, calendar with tasks, meters, now playing, lyrics, visualizer, weather, activity."],
  ["Lock screen", "super+l", "idle lock and screen-off, all in Quickshell."],
  ["Screenshots", "super+p", "area, screen, editor with arrows and stickers, OCR, QR, recordings, GIFs."],
  ["Notifications", "", "the shell is the server. DND also mutes chat apps, except calls."],
  ["Batteries", "", "laptop, mice, keyboards, headsets, gamepads, even ones that only talk to their own app."],
  ["Settings", "super+,", "rebind any key by pressing it, layouts, pointer, light or dark mode, English and Russian."],
  ["Fun", "", "rain, snow, seasons, screensavers, pranks, pixel trophies and secrets."],
  ["Everywhere", "", "terminal, fish prompt, fastfetch, cursor, login screen and apps follow the colors."],
];
const shots = [
  ["panel.jpg", "control panel: sound, screen, wifi, bluetooth, tools"],
  ["picker.jpg", "wallpaper picker with live duotone preview"],
  ["login.jpg", "login screen (SDDM) in the same colors"],
  ["desk.jpg", "THE DESKTOP"],
];
const steps = [
  ["packages", "what's missing for your choices"], ["compositor", "any of them, or all"],
  ["config", "saltator's, yours is saved first"], ["login", "the SDDM theme"],
  ["wallpapers", "generated, classics, coast"], ["font", "Cozette"], ["cursor", "Catppuccin, recolored"],
  ["terminal", "foot + fish + starship"], ["extras", "visualizer, OCR, recording, music..."],
];

const $ = id => document.getElementById(id);
const esc = s => String(s).replace(/[&<>"']/g, c => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" })[c]);

function render() {
  $("distros").innerHTML = distros.map(([n, st, d]) =>
    `<a class="card tile" href="https://github.com/ignatiliya1/saltator#which-systems"><b>${esc(n)}</b>` +
    `<span class="st${st === "should work" ? " dim" : ""}">${esc(t(st))}</span><p>${esc(t(d))}</p></a>`).join("");
  $("comps").innerHTML = comps.map(([n, url, d]) =>
    `<a class="card tile" href="${esc(url)}"><b>${esc(n)}</b><p>${esc(t(d))}</p></a>`).join("");
  $("features").innerHTML = features.map(([n, k, d]) =>
    `<div class="card feat"><h3>${esc(t(n))}${k ? `<kbd>${esc(k)}</kbd>` : ""}</h3><p>${esc(t(d))}</p></div>`).join("");
  $("track").innerHTML = shots.map(([f, c]) =>
    `<figure><div class="card shot"><img class="duo" src="${esc(f)}" alt="${esc(t(c))}" width="1920" height="1080" loading="lazy"></div>` +
    `<figcaption>${esc(t(c).toLowerCase())}</figcaption></figure>`).join("");
  $("steps").innerHTML = steps.map(([n, d]) => `<li><b>${esc(t(n))}</b><span>${esc(t(d))}</span></li>`).join("");
  for (const el of document.querySelectorAll("[data-t]")) {
    el.dataset.en ??= el.textContent;
    el.textContent = t(el.dataset.en);
  }
  $("lang").textContent = lang === "en" ? "RU" : "EN";
  document.documentElement.lang = lang;
  count();
}

// ---- palette: CSS vars + the duotone filter's tables (dark -> mid -> light of the wallpaper ramp)
let pal = "wine", mode = "dark";
const hex = h => [1, 3, 5].map(i => parseInt(h.slice(i, i + 2), 16) / 255);
function apply() {
  const p = PAL[pal][mode], r = document.documentElement.style;
  for (const [k, v] of Object.entries(p)) r.setProperty("--" + k.replace("_", "-"), v);
  document.documentElement.style.colorScheme = mode;
  const [a, b, c] = PAL[pal].wall.map(hex);
  ["fr", "fg", "fb"].forEach((id, i) => $(id).setAttribute("tableValues", `${a[i]} ${b[i]} ${c[i]}`));
  $("palName").textContent = pal + (mode === "light" ? " · light" : "");
  for (const el of document.querySelectorAll(".chip")) el.classList.toggle("on", el.dataset.p === pal);
  $("dark").classList.toggle("on", mode === "dark");
  $("light").classList.toggle("on", mode === "light");
  try { localStorage.setItem("saltator-site", JSON.stringify({ pal, mode, lang })); } catch (e) {}
}
$("chips").innerHTML = Object.keys(PAL).map(n =>
  `<button class="blk chip" type="button" data-p="${n}"><i style="background:${PAL[n].dark.fg}"></i>${n}</button>`).join("");
$("chips").addEventListener("click", e => { const b = e.target.closest(".chip"); if (b) { pal = b.dataset.p; apply(); } });
$("dark").addEventListener("click", () => { mode = "dark"; apply(); });
$("light").addEventListener("click", () => { mode = "light"; apply(); });
$("lang").addEventListener("click", () => { lang = lang === "en" ? "ru" : "en"; render(); apply(); });

// ---- copy the install line
$("copy").addEventListener("click", async () => {
  try { await navigator.clipboard.writeText($("cmd").textContent); $("copy").textContent = t("copied"); }
  catch (e) { getSelection().selectAllChildren($("cmd")); }
  setTimeout(() => { $("copy").textContent = t("copy"); }, 1500);
});

// ---- gallery: prev / next, arrow keys, the counter follows the scroll
const track = $("track");
const at = () => Math.round(track.scrollLeft / Math.max(1, track.clientWidth + 18));
function go(d) { const f = track.children[Math.max(0, Math.min(shots.length - 1, at() + d))]; f?.scrollIntoView({ behavior: "smooth", block: "nearest", inline: "center" }); }
function count() { $("count").textContent = `${at() + 1} / ${shots.length}`; }
$("prev").addEventListener("click", () => go(-1));
$("next").addEventListener("click", () => go(1));
track.addEventListener("scroll", count, { passive: true });
track.tabIndex = 0;
track.addEventListener("keydown", e => { if (e.key === "ArrowLeft") go(-1); if (e.key === "ArrowRight") go(1); });

// ---- the bar's clock
const tick = () => { const d = new Date(); $("clock").textContent = String(d.getHours()).padStart(2, "0") + ":" + String(d.getMinutes()).padStart(2, "0"); };
tick(); setInterval(tick, 10000);

// ---- start: last choice, else wine / dark / the browser's language
try {
  const s = JSON.parse(localStorage.getItem("saltator-site") || "{}");
  if (PAL[s.pal]) pal = s.pal;
  if (s.mode === "light" || s.mode === "dark") mode = s.mode;
  lang = s.lang === "ru" || s.lang === "en" ? s.lang : (navigator.language || "").startsWith("ru") ? "ru" : "en";
} catch (e) {}
render();
apply();
}
