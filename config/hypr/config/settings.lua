-- saltator look: dwindle tiling, square tiles, light 2px border + dark 2px outer ring, 18px gaps
local c = saltator_colors

hl.config({
  general = {
    layout = "dwindle",
    border_size = 2,
    gaps_in = 9,          -- 9 + 9 = 18 between windows, like umbriel gap = 18
    gaps_out = 18,
    float_gaps = 18,
    resize_on_border = true,
    extend_border_grab_area = 15,
    col = {
      active_border = c.fg,
      inactive_border = c.mid,
    },
  },

  decoration = {
    rounding = 0,
    active_opacity = 1.0,
    inactive_opacity = 1.0,
    -- the dark outer ring: a hard 2px "shadow" around the border
    shadow = {
      enabled = true,
      range = 2,
      render_power = 1,
      sharp = true,
      color = c.outer,
      color_inactive = c.outer,
    },
    blur = { enabled = false },
  },

  dwindle = {
    preserve_split = false,
  },

  input = {
    kb_layout = "us",
    kb_options = "grp:alt_shift_toggle",
    accel_profile = "flat",
    follow_mouse = 1,     -- focus follows mouse, like umbriel "sloppy"
    touchpad = {
      natural_scroll = true,
      tap_to_click = true,
      clickfinger_behavior = true,
      disable_while_typing = false,
    },
  },

  cursor = {
    no_hardware_cursors = false,
  },

  misc = {
    focus_on_activate = false,
    font_family = "CozetteVector",
    disable_hyprland_logo = true,
    disable_splash_rendering = true,
    background_color = c.outer,
  },
})

-- snappy, flat animations (the saltator look has no bounce)
hl.curve("saltator", { type = "bezier", points = { {0.2, 0.9}, {0.3, 1} } })
hl.animation({ leaf = "windows",    enabled = true, speed = 3, bezier = "saltator", style = "popin 95%" })
hl.animation({ leaf = "windowsOut", enabled = true, speed = 3, bezier = "saltator", style = "popin 95%" })
hl.animation({ leaf = "border",     enabled = true, speed = 3, bezier = "saltator" })
hl.animation({ leaf = "fade",       enabled = true, speed = 3, bezier = "saltator" })
hl.animation({ leaf = "layers",     enabled = true, speed = 3, bezier = "saltator", style = "fade" })
hl.animation({ leaf = "workspaces", enabled = true, speed = 3, bezier = "saltator", style = "fade" })
