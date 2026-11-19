-- Keep only your personal keybinding overrides here. Add new bindings or
-- unbind defaults before replacing them.

-- See current bindings and descriptions:
--   omarchy menu keybindings --print

-- To disable every Omarchy default binding, set this in
-- ~/.config/hypr/hyprland.lua before require("default.hypr.omarchy"), then add
-- only the bindings you want below:
--   omarchy_default_bindings = false

-- To disable all preinstalled app/webapp bindings, set:
--   omarchy_preinstalled_bindings = false

-- Add a new binding.
-- o.bind("SUPER + SHIFT + R", "SSH", "alacritty -e ssh your-server")

-- Change an existing binding by unbinding it first, then binding the key again.
-- This example changes SUPER+SPACE from the launcher to the Omarchy root menu.
-- hl.unbind("SUPER + SPACE")
-- o.bind("SUPER + SPACE", "Omarchy menu", "omarchy-menu toggle root")

-- Disable a default binding without replacing it.
-- hl.unbind("SUPER + SHIFT + B")

-- Screenshot keybindings (replaces default PRINT binding)
hl.unbind("PRINT")
o.bind("CTRL + SHIFT + 4", "Screenshot (region)", "omarchy capture screenshot region")
o.bind("CTRL + SHIFT + S", "Screenshot (fullscreen)", "omarchy capture screenshot fullscreen")

-- OCR text extraction (was SUPER + CTRL + PRINT, but no Print key on this keyboard)
hl.unbind("SUPER + CTRL + PRINT")
o.bind("SUPER + CTRL + SHIFT + 4", "Extract text (OCR)", "omarchy capture text")

-- ---------------------------------------------------------------------------
-- Personal bindings (omarchy-setup)
--

-- SUPER+CTRL+ALT+S: toggle suspend-on-lid-close so agents keep working with
-- the lid shut. Runs ~/.local/bin/lid-sleep; state shows in the bar via the
-- LidAwake indicator in ajisrael.indicators.
o.bind("SUPER + CTRL + ALT + S", "Lid sleep toggle", "lid-sleep")

-- SUPER + click: open the link under the pointer in the browser (the
-- Cmd-click habit; ~/.local/bin/open-link-under-cursor reads it out of the
-- foot + tmux pane under the pointer, OSC 8 links included). Omarchy's
-- SUPER + left-drag still moves windows: with a drag threshold, a press that
-- moves past it starts the move, one released before it is a click.
hl.config({ binds = { drag_threshold = 10 } })
o.bind("SUPER + mouse:272", "Open link under cursor", "open-link-under-cursor", { click = true })

-- Logitech MX Keys examples:
-- o.bind("SUPER + SHIFT + S", nil, "omarchy-capture-screenshot")
-- o.bind("SUPER + H", nil, "voxtype record toggle")
-- o.bind("SUPER + PERIOD", nil, "omarchy-shell shell toggle omarchy.emojis")

-- SUPER + + / SUPER + -: resize text in the focused foot terminal. Foot owns
-- Ctrl + = / Ctrl + - as its font increase/decrease keys, so forward those with
-- the same down/up split Omarchy uses for its clipboard shortcuts (sending a
-- bare shortcut can leave synthetic key state stuck/repeating). On this
-- keyboard + is SHIFT + code:21 and - is code:20. Only foot windows tagged
-- "terminal" are targeted so other apps don't zoom.
local function send_shortcut_once(mods, key)
  return function()
    hl.dispatch(hl.dsp.send_key_state({ mods = mods, key = key, state = "down" }))

    hl.timer(function()
      hl.dispatch(hl.dsp.send_key_state({ mods = mods, key = key, state = "up" }))
    end, { timeout = 50, type = "oneshot" })
  end
end

local function active_window_is_terminal()
  local window = hl.get_active_window()
  if not window then
    return false
  end

  for _, tag in ipairs(window.tags or {}) do
    if tag:gsub("%*$", "") == "terminal" then
      return true
    end
  end

  return false
end

local function terminal_font_shortcut(mods, key)
  return function()
    if active_window_is_terminal() then
      send_shortcut_once(mods, key)()
    end
  end
end

-- Replaces Omarchy's "Expand window down".
o.rebind("SUPER + SHIFT + code:21", "Terminal text larger", terminal_font_shortcut("CTRL", "equal"))
-- Replaces Omarchy's "Expand window left".
o.rebind("SUPER + code:20", "Terminal text smaller", terminal_font_shortcut("CTRL", "minus"))

-- F9 push-to-talk. Toggle dictation uses the Omarchy default Alt + Space
-- (Option + Space on this keyboard), so no override is needed here.
if o.dictation_installed and o.dictation_installed() then
  o.bind_hold("F9", "Start dictation (push-to-talk)", "omarchy-dictation start", "Stop dictation (push-to-talk)", "omarchy-dictation stop")
end
