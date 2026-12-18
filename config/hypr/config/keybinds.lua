-- saltator keybinds, ported 1:1 from ~/.config/umbriel/config.toml where Hyprland has an equivalent
local M = (_G.mainMod or "SUPER") .. " + "
local term = _G.terminal or "foot"
local function run(cmd) return hl.dsp.exec_cmd(cmd) end

-- ---- per-monitor workspaces, like umbriel: monitor 0 owns 1..10, monitor 1 owns 11..20, ...
-- (keep in sync with saltator-hypr)
local function base()
  local m = hl.get_active_monitor()
  if not m then return 0 end
  return m.id * 10
end
local function cur_index()
  local m = hl.get_active_monitor()
  local ws = m and m.active_workspace
  if not ws or not ws.id then return 1 end
  local i = ws.id - base()
  if i < 1 or i > 10 then return 1 end
  return i
end
local function go(i) hl.dispatch(hl.dsp.focus({ workspace = base() + i })) end
local function send(i) hl.dispatch(hl.dsp.window.move({ workspace = base() + i })) end

for i = 1, 10 do
  local key = tostring(i % 10)
  hl.bind(M .. key, function() go(i) end)
  hl.bind(M .. "SHIFT + " .. key, function() send(i) end)
end
-- previous / next workspace on this monitor (umbriel Mod+Up/Down fell through to these at the edge)
hl.bind(M .. "Page_Up", function() go(math.max(1, cur_index() - 1)) end)
hl.bind(M .. "Page_Down", function() go(math.min(10, cur_index() + 1)) end)
hl.bind(M .. "mouse_up", function() go(math.max(1, cur_index() - 1)) end)
hl.bind(M .. "mouse_down", function() go(math.min(10, cur_index() + 1)) end)
hl.bind(M .. "SHIFT + Page_Up", function() send(math.max(1, cur_index() - 1)) end)
hl.bind(M .. "SHIFT + Page_Down", function() send(math.min(10, cur_index() + 1)) end)

-- ---- apps
hl.bind(M .. "Q", run(term))
hl.bind(M .. "A", run("saltator cava"))
hl.bind(M .. "ALT + A", run("saltator cava blocks"))
hl.bind(M .. "CTRL + A", run("saltator cava bands"))
hl.bind(M .. "SHIFT + W", run("saltator wall"))
hl.bind(M .. "S", run("saltator panel"))
hl.bind(M .. "comma", run("saltator settings"))
hl.bind(M .. "V", run("saltator clip"))
hl.bind(M .. "N", run("saltator notifs"))
hl.bind(M .. "B", run("xdg-open https://"))
hl.bind(M .. "E", run("saltator files"))
hl.bind(M .. "R", run("saltator launcher"))
hl.bind(M .. "M", run("saltator lyrics"))
hl.bind(M .. "SHIFT + M", run("saltator music"))

-- ---- windows
hl.bind(M .. "C", hl.dsp.window.close())
hl.bind(M .. "ALT + F", hl.dsp.window.fullscreen({ mode = "maximized", action = "toggle" }))
hl.bind(M .. "F", hl.dsp.window.fullscreen({ action = "toggle" }))
hl.bind(M .. "Z", hl.dsp.window.float({ action = "toggle" }))
hl.bind(M .. "T", hl.dsp.layout("togglesplit"))
hl.bind(M .. "mouse:272", hl.dsp.window.drag(), { mouse = true })
hl.bind(M .. "mouse:273", hl.dsp.window.resize(), { mouse = true })

-- focus / move (left/right cross onto the other monitor at the edge)
hl.bind(M .. "Left", hl.dsp.focus({ direction = "left" }))
hl.bind(M .. "Right", hl.dsp.focus({ direction = "right" }))
hl.bind(M .. "Up", hl.dsp.focus({ direction = "up" }))
hl.bind(M .. "Down", hl.dsp.focus({ direction = "down" }))
hl.bind(M .. "SHIFT + Left", hl.dsp.window.move({ direction = "l" }))
hl.bind(M .. "SHIFT + Right", hl.dsp.window.move({ direction = "r" }))
hl.bind(M .. "SHIFT + Up", hl.dsp.window.move({ direction = "u" }))
hl.bind(M .. "SHIFT + Down", hl.dsp.window.move({ direction = "d" }))

-- resize (~5% of a 1080p screen)
hl.bind(M .. "CTRL + Left", hl.dsp.window.resize({ x = -96, y = 0, relative = true }), { repeating = true })
hl.bind(M .. "CTRL + Right", hl.dsp.window.resize({ x = 96, y = 0, relative = true }), { repeating = true })
hl.bind(M .. "CTRL + Up", hl.dsp.window.resize({ x = 0, y = -54, relative = true }), { repeating = true })
hl.bind(M .. "CTRL + Down", hl.dsp.window.resize({ x = 0, y = 54, relative = true }), { repeating = true })

-- ---- screenshots / tools
hl.bind(M .. "P", run("saltator shot area"))
hl.bind(M .. "SHIFT + P", run("saltator shot edit"))
hl.bind(M .. "ALT + P", run("saltator shot full"))
hl.bind(M .. "SHIFT + S", run("saltator capture"))
hl.bind(M .. "SHIFT + R", run("saltator restart"))
hl.bind(M .. "CTRL + R", run("saltator rec"))
hl.bind(M .. "SHIFT + ALT + R", run("saltator rec full"))
hl.bind(M .. "SHIFT + C", run("saltator pick"))
hl.bind(M .. "SHIFT + T", run("saltator ocr"))
hl.bind(M .. "ALT + Q", run("saltator qr"))
hl.bind(M .. "SHIFT + N", run("saltator night"))
hl.bind(M .. "SHIFT + I", run("saltator awake"))
hl.bind(M .. "L", run("saltator lock"))
hl.bind("Print", run("saltator shot area"))

-- ---- media / volume / brightness (also work on the lock screen)
local media = {
  { M .. "space", "playerctl play-pause", false },
  { M .. "ALT + Left", "playerctl previous", true },
  { M .. "ALT + Right", "playerctl next", true },
  { M .. "ALT + Up", "wpctl set-volume -l 1.5 @DEFAULT_AUDIO_SINK@ 5%+", true },
  { M .. "ALT + Down", "wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-", true },
  { M .. "ALT + M", "wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle", false },
  { "XF86AudioRaiseVolume", "wpctl set-volume -l 1.5 @DEFAULT_AUDIO_SINK@ 5%+", true },
  { "XF86AudioLowerVolume", "wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-", true },
  { "XF86AudioMute", "wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle", false },
  { "XF86AudioMicMute", "wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle", false },
  { "XF86AudioPlay", "playerctl play-pause", false },
  { "XF86AudioPause", "playerctl play-pause", false },
  { "XF86AudioNext", "playerctl next", true },
  { "XF86AudioPrev", "playerctl previous", true },
  { M .. "F11", "saltator bright -5", true },
  { M .. "F12", "saltator bright +5", true },
  { "XF86MonBrightnessDown", "saltator bright -5", true },
  { "XF86MonBrightnessUp", "saltator bright +5", true },
}
for _, b in ipairs(media) do
  hl.bind(b[1], run(b[2]), { locked = true, repeating = b[3] })
end

-- ---- session
hl.bind(M .. "SHIFT + E", hl.dsp.exit())

-- ---- gaming mode: every key goes to the game; only Mod+Shift+G and media keys still work
hl.bind(M .. "SHIFT + G", hl.dsp.submap("game"))
hl.define_submap("game", function()
  hl.bind(M .. "SHIFT + G", hl.dsp.submap("reset"))
  for _, b in ipairs(media) do
    hl.bind(b[1], run(b[2]), { locked = true, repeating = b[3] })
  end
end)
