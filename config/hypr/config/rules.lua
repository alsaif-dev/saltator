-- saltator settings window (quickshell FloatingWindow, matched by title)
hl.window_rule({
  name = "saltator-settings",
  match = { title = "^saltator settings$" },
  float = true,
  size = "1000 680",
  center = true,
})

-- saltator screenshot editor
hl.window_rule({
  name = "saltator-shot",
  match = { title = "^saltator shot$" },
  float = true,
  size = "1400 860",
  center = true,
})

-- apps asking to maximize themselves would break the tiling look
hl.window_rule({
  name = "suppress-maximize",
  match = { class = ".*" },
  suppress_event = "maximize",
})

-- XWayland drag fix (from the stock config)
hl.window_rule({
  name = "fix-xwayland-drags",
  match = { class = "^$", title = "^$", xwayland = true, float = true, fullscreen = false, pin = false },
  no_focus = true,
})
