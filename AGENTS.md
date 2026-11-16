# Agent instructions for omarchy-setup

Omarchy box (hostname still `archeus`): MacBookPro12,1 running Omarchy
(Hyprland + Quickshell). This repo tracks everything layered on top of the
stock Omarchy base: the MacBookPro12,1 keyboard/trackpad fix stack, actkbd
backlight stepping, the composed tmux workflow, and (Phase 4.3) a slimmed
home-manager flake for user-scope config.

`~/arch-setup` is the previous setup's repo, kept as a historical archive -
read it for context (its docs/ hold the full keyboard saga and the migration
plan), never evolve it. New work happens here.

## Commit messages

Follow vendor/dotfiles/home/instructions/COMMITS.md (the dotfiles convention):
`<prefix><risk> - <message>` with the dash at position 5. Prefixes: f/r/b/t/d/c/a
(feature, refactor, bugfix, test, docs, chore/config, automated); risk is
lowercase = min, uppercase = medium, `!` = high, `!!` = critical. One prefix,
one risk per commit; most commits minimum risk.

## Core philosophy: compose, don't overwrite

The user deliberately keeps Omarchy defaults wherever possible and layers
customizations on top. When integrating anything:

- Never replace an Omarchy-seeded config wholesale; append a clearly-marked
  personal section or use Omarchy's override points (`~/.config/hypr/*.lua`
  stubs exist exactly for this).
- `/usr/share/omarchy/` is package-owned: READ-ONLY, never edit. Reading is
  encouraged (`omarchy commands`, `cat $(which omarchy-<cmd>)` to understand
  behavior).
- `~/.config/**` is user-owned; Omarchy updates never touch it. Only
  `omarchy refresh <app>` (backs up first) or `omarchy reinstall configs`
  (DANGEROUS once home-manager owns `$HOME` - writes through symlinks)
  reset them.
- Theming flows through `omarchy theme set <name>` at runtime. Do not
  hardcode palettes into themed configs (the old Tokyo Night blocks from
  arch-setup were dropped for this reason).

## Two apply surfaces, both run BY THE USER

- System layer: `./build/omarchy-setup.sh` (self-sudoes, idempotent).
- User layer: `./rebuild.sh` (home-manager switch; lands with Phase 4.3).

Never run either on the user's behalf. Validate instead and tell the user
the change is ready to apply.

## vendor/dotfiles is a git subtree - never edit it here

`vendor/dotfiles` is the user's macOS dotfiles repo (`ajisrael/dotfiles`,
branch `main`), vendored with `git subtree --squash` as the single source of
everything shared between the two machines: the tmux base config, the
sessionizer family + `tmux-my-todos`, the global agent AGENTS.md and
COMMITS.md, and the axi-family pins (`home/skills/install-axi-family.sh`).
This repo links those files in place (`vendored` in home.nix, relative
symlinks in `config/tmux/`); its Mac-only parts (flake, zsh, Homebrew, ...)
are inert here.

Never edit files under `vendor/` - a local edit forks the shared config and
conflicts on the next pull. Make the change in dotfiles (keeping the Mac
working; machine differences go through hook points like
`~/.config/tmux-sessionizer/search-dirs` or `TMUX_MY_TODOS_DIR`, defaulting
to the Mac's behaviour), push it, then:

```sh
git subtree pull --prefix vendor/dotfiles git@github.com:ajisrael/dotfiles.git main --squash
```

Its own nvim submodule pointer arrives as a gitlink, registered in
`.gitmodules` with `update = none` so it is never checked out (this box's
nvim is `config/nvim`); without that entry `git submodule status` fails.
Lint findings in vendored scripts are fixed upstream - verify.sh's
shellcheck gate skips `vendor/`. Commits in dotfiles use the GitHub noreply
author email (set in that clone's local config) - the repo is public.

## zsh (login shell): shared zshrc + config/zsh/

Interactive shells are zsh + oh-my-zsh + Powerlevel10k. `~/.zshrc` is the
vendored dotfiles `home/zsh/zshrc` (it sources `personal.zsh` next to its
real location); this machine plugs in through the hooks it sources:

- `config/zsh/pre-omz.zsh` (`~/.config/zsh/pre-omz.zsh`, before oh-my-zsh):
  oh-my-zsh is the AUR `oh-my-zsh-git` at `/usr/share/oh-my-zsh`, so
  `ZSH_CUSTOM` is a user dir of HM symlinks into the packaged p10k theme
  (AUR `zsh-theme-powerlevel10k`) and plugins (extra), the cache moves to
  `~/.cache/oh-my-zsh`, and omz's self-updater is off (pacman updates it).
- `config/zsh/omarchy.zsh` (`~/.config/zsh/local.zsh`, after): what
  Omarchy's bash rc gives bash - `envs` (under sh emulation), mise/zoxide/fzf/
  try init, Omarchy's `aliases` + `fns/*`, the `omarchy` completion via
  bashcompinit - plus the opencode `.env` wrapper. Starship is NOT used.
  Trap: an existing alias expands inside a function definition, so Omarchy's
  `ga()` failed to parse under omz's `ga` alias; the overlay unaliases names
  a file defines as functions before sourcing it. Keep that if adding files.
- `config/zsh/p10k.zsh` (`~/.p10k.zsh`): sources the vendored `p10k.zsh`,
  then remaps its fixed xterm-256 greys to ANSI 0-15 so the prompt follows
  `omarchy theme set`. Never use 16-255 or hex colours in prompt config.

`.bashrc` stays HM-managed: scripts and `bash -i` still use it, and both
shells share env through `hm-session-vars.sh` (put new env in
`home.sessionVariables`/`home.sessionPath`, not in either rc file).
`./verify.sh` starts an interactive zsh under a pty in a clean env and FAILs
on any startup output - run it after touching any of these files.

## Working on tmux configurations

Always test changes against a separate tmux server/socket so as not to
interfere with the server used for active development:

```sh
tmux -L verify-$$ -f config/tmux/tmux.conf new-session -d   # then list-keys/show-hooks
tmux -L verify-$$ kill-server                               # ALWAYS clean up
```

(`./verify.sh` does the same check end to end.) Keep socket paths short:
`-S`/`TMUX_TMPDIR` under a deep scratch dir exceeds the 108-byte Unix
socket limit ("File name too long").

Layout: `config/tmux/tmux.conf` sources `tmux.base.conf` (resolved next to
itself via `#{d:current_file}`, so HM links both into `~/.config/tmux/`),
then layers this machine's overlay. `tmux.base.conf` is a repo symlink to
the vendored `vendor/dotfiles/home/tmux.conf` (see above). Likewise
`config/tmux/tmux-scripts/` holds relative symlinks to the vendored
sessionizer family plus the local-only `tmux-my-notes` - it stays the one
PATH entry, so running tmux servers keep resolving the scripts across
changes. The overlay may only carry what this machine needs differently:
theming (named ANSI colours for every hex option the base sets - hex
freezes the bar against `omarchy theme set`; RGB + `focus-events` for nvim's
theme reload), the Wayland clipboard, and repo-only bindings. Omarchy's own
tmux bindings are deliberately NOT kept.

Note the grep trap: `tmux list-keys` shows ALL key tables; filter with
`list-keys -T prefix`. Both files are HM links into the repo, so edits are
live: reload with `tmux source-file ~/.config/tmux/tmux.conf`. Sourcing
never unsets options/bindings an older config set - only a server restart
gives a clean slate (the user's call; agents never kill the server).

## home-manager scope boundary

HM stays user-scope only and must not expand into desktop-config territory:

- Agent attention toasts (config/opencode/plugins/omarchy-notify.ts, HM-linked
  into ~/.config/opencode/plugins/) fire Omarchy notification-daemon toasts
  via omarchy-notification-send when a session needs the user (permission,
  question, error, idle-after-work). Each toast carries an omarchy-exec hint
  -> config/bin/omarchy-notification-jump (HM-linked to ~/.local/bin/), which
  on click switches the attached tmux client to the notifying window, makes
  its pane active, and raises the foot window (found by walking the tmux
  client's ppid ancestry against hyprctl clients). Load-bearing details: the
  exec command is resolved at TOAST TIME (socket + TMUX_PANE from the
  opencode process env) because click time runs from the shell process with
  no tmux env; a libnotify "default" action would instead keep opencode
  blocked on the toast and die unanswered on shell restart. Omarchy popups
  render no inline buttons (only one click action), so permission toasts
  click through to config/bin/omarchy-permission-menu: Omarchy's option menu
  with Accept/Reject POSTing `{"response":"once"|"reject"}` to the opencode
  server the plugin bakes into the exec (serverUrl is a PluginInput field)
  and "Jump to window" falling through to the jump script. Suppression:
  paneIsVisible() compares the pane's session:window against every attached
  client's current view, so toasts only fire when the user is NOT looking at
  that window. Restart opencode to pick up plugin edits.

- HM owns: `.zshrc` + `.p10k.zsh` + `~/.config/zsh/` (see "zsh" below),
  `.bashrc` (composed over omarchy's env-bootstrap + rc),
  `.ssh/config`, `.config/git/ignore`, `.config/tmux/tmux.conf`,
  opencode JSONs, agent skills (config/skills/, linked into
  `~/.agents/skills/` + `~/.claude/skills/`), the global agent context
  (vendored dotfiles AGENTS.md as `~/.config/opencode/AGENTS.md`, plus
  instructions into `~/.agents/instructions/`), the npm-global prefix that
  holds pinned axi-family CLIs (vendored install-axi-family.sh, generating
  SKILL.md into config/skills/),
  `home.sessionPath` (tmux-scripts, npm-global bin), packages not in
  Arch repos (treehouse, uv), and the AC stay-awake watcher
  (`config/bin/ac-stay-awake` -> `~/.local/bin/`, `ac-stay-awake.service`
  user unit): flips Omarchy's idle stay-awake flag while plugged in so the
  screen never blanks or locks on AC power, and the waynergy client
  (`config/waynergy/config.ini` -> `~/.config/waynergy/`, `waynergy.service`
  user unit): the AUR `waynergy` binary is the system layer, its wlr backend
  injects the synergy server's input via Hyprland's virtual pointer/keyboard
  (no portal, no uinput). The synergy server is a macOS primary, so the
  waynergy config pins the mac keycodes map (`xkb_keymap`, kVK+8 codes) with
  `xkb_key_offset = 7` - keyboard keys arrive as raw macOS scancodes, not evdev.
  Mac Command is an exception: the server sends it as raw 56 (kVK+1), so the
  `[raw-keymap]` entry `56 = 64` is what makes it land on Super. Two layers are
  load-bearing and both live in the repo:
  (1) `56 = 64` (+ xkb_key_offset 7 = keycode 71) so the wlr backend emits
  71 - 8 = 63 = the `LWIN` keycode in the mac map; and (2) the keymap ALSO maps
  keycode 71 to `Super_L` (`<LWIN2> = 71` + symbols entry): Hyprland keybinds
  read `m_lastMods` from waynergy's `modifiers` request, which is serialized
  from waynergy's own internal xkb state fed by keycode 71. Without layer (2)
  the Command key types text but never triggers SUPER keybinds (workspace
  switch etc.) - which is precisely the bug we fixed. When debugging, remember
  waynergy tracks modifiers itself (synergy's server mod mask is ignored); the
  emitted protocol keycode is always `key - 8`.
- Package placement rule: available in the Arch repos -> `omarchy pkg add`
  (system layer, e.g. ansible-core). AUR-only -> `yay` directly (system layer,
  e.g. blesh-git) - `omarchy pkg add` is just `pacman -S`, it cannot reach AUR.
  NOT packaged anywhere or needing user-scope pinning -> `home.packages`
  (nix layer). Never both.
- HM deliberately does NOT own: `~/.config/git/config` (hand-maintained on
  this box - don't add programs.git), shell/theme/terminal config (omarchy
  owns those), and `~/.claude/settings.json` (runtime state that `alfred`
  rewrites - it injected the SessionStart/End hooks and kept a
  `settings.json.alfred-bak`). The Claude statusLine block pointing at
  `~/.claude/statusline-command.sh` was added by hand; the script itself IS
  managed (vendored dotfiles link in home.nix) and its colors are ANSI 0-15
  so they follow `omarchy theme set`. If alfred rewrites settings.json again
  and drops statusLine, re-add the 3-line block.
- Exception: the hyprland personal override stubs ARE HM-owned (Phase 5
  landed early). `config/hypr/{bindings,input,monitors}.lua` are linked into
  `~/.config/hypr/` (see `home.nix`), and the nix-store target is writable.
  Do NOT edit them under `~/.config/hypr/` directly; edit the repo copy and
  run `./rebuild.sh`.
- After a `./rebuild.sh` swap, Hyprland does NOT auto-reload configs replaced
  by symlinks. rebuild.sh now runs `hyprctl reload` (and prints any
  `hyprctl configerrors`) at the end, so a rebuild is fully self-contained.
  If editing hypr files directly (no rebuild), still run `hyprctl reload` and
  check `hyprctl configerrors` yourself.
- SUPER + click opens the link under the pointer (`config/bin/open-link-under-cursor`,
  bound as a `click` bind in `bindings.lua`). Hyprland consumes SUPER + click
  and foot cannot click-open, so the script maps the pointer to a cell (monitor
  scale, foot `pad`, tmux `client_cell_width/height`, status line, pane
  geometry, copy-mode scroll) and reads the OSC 8 link or plain URL there with
  `capture-pane -e`. Only foot windows running tmux; anything else is a silent
  no-op. `binds:drag_threshold` keeps SUPER + drag as Omarchy's window move.
  Test with `open-link-under-cursor --at X,Y --dry-run`.
- Do NOT add HM modules that generate hyprland-style desktop config; track
  plain override files under `config/hypr/` instead.
- `config/hypr/input.lua` deliberately blanks `input.kb_options` to undo
  Omarchy's `compose:caps,shift:both_capslock_cancel` default (Caps Lock as
  the Compose macro key, real Caps Lock moved to both-Shifts). Consequences to
  remember: the `~/.XCompose` sequences (`Caps+m s` emoji, `Caps+space n`
  identity) become unreachable, and `omarchy-fcitx5.service` is now pointless
  (safe to leave enabled - it just never fires). Gotcha when debugging:
  `input.kb_options` is applied per-keyboard at keyboard-init time and is NOT
  retro-fitted to virtual keyboards that already exist, so after any change
  `hyprctl devices` still shows the OLD options on
  `hl-virtual-keyboard-waynergy` until that service restarts. Since waynergy
  injects ALL Mac-keyboard input through its virtual keyboard, a kb_options
  change is only really live for the Mac once `waynergy.service` has restarted.
  Verify per-keyboard with
  `hyprctl -j devices | jq -r '.keyboards[] | "\(.name) \(.options)"'`.

## config/nvim is a submodule (the user's kickstart.nvim fork)

`config/nvim` is a git submodule of `ajisrael/kickstart.nvim`, the same fork
the macOS dotfiles repo pins, HM-linked to `~/.config/nvim`. It is shared
with the Mac, so every change must work on both: Omarchy-only behaviour is
guarded inside the fork (the theme pipeline runs only when `omarchy` or its
theme state file exists - off Omarchy it is plain tokyonight; the OSC 52 /
wl-copy clipboard is skipped on macOS). Never re-vendor it or patch it here.

Change it in the fork, then bump the pointer:

```sh
cd config/nvim && git pull origin master && cd ../..
git add config/nvim && git commit   # records the new submodule commit
```

Commits made inside the submodule use the GitHub noreply author email
(set in its local git config) - the fork is public. `nvim-pack-lock.json`
is gitignored in the fork on purpose: Omarchy theme switches add plugins,
so a shared lockfile would churn between machines. Fresh clones need
`git clone --recurse-submodules` (or `git submodule update --init`).

## Radio recovery scripts (maint/)

`maint/bt-recover` and `maint/wifi-recover` are manual one-shot recovery
helpers (mirror-style CLIs: no args = recover-if-degraded, `--check` probes,
`--force` ignores health). The wifi-recover AUTO-hook is DISABLED: suspension
is back to stock (see "Suspend debugging" below). `maint/wifi-cycle-test`
reproduces a suspend/resume cycle and does a basic Wi-Fi health probe (no
firmware-recovery dependency); manual WiFi recovery lives in the repo copy of
`maint/wifi-recover`.

## Suspend debugging (keyboard/trackpad die after wake)

The keyboard/trackpad after deep sleep is the documented SPI bug
(docs/macbookpro12-1-keyboard-s3-resume.md) fixed by the patched kernel
(`0002-spi-pxa2xx-lpss-s3-resume.patch`). As of 2026-09 the repo's brcmfmac
auto-reload hook (`brcmfmac-reload` + `/usr/local/sbin/wifi-recover`) is
removed: `maint/disable-suspend-hooks.sh` backs up and removes both and
installs the pure-logging `config/systemd/system-sleep/zz-suspend-debug` hook
in their place (runs as root via systemd; sets `pm_print_times` and snapshots
dmesg/journal/lsmod to `/var/log/suspend-debug/`). Use `maint/suspend-report`
after a wake for a paste-ready timeline. Reading it: applespi `SPI transfer
timed out`/`-110` = SPI S3 path failed despite the patch; brcmfmac reload/wedge
lines with no SPI errors = the WiFi wedge. Do not re-add the wifi auto-hook
without re-arming the diagnostic loop first.

Wi-Fi wedge after suspend: BCM43602 firmware stops answering and every
cfg80211 call returns -5 (EIO) while the interface stays UP and rfkill stays
unblocked, so the shell wifi module shows an empty list in both states. The
blast radius of the fix is a driver reload. LOAD-BEARING ORDER: `brcmfmac_wcc`
holds a reference on `brcmfmac`, so `modprobe -r brcmfmac` alone ALWAYS
fails silently - unload `brcmfmac_wcc` first, then `brcmfmac`, then
`modprobe brcmfmac_wcc` (pulls the core back in). Never "simplify" an inline
`modprobe -r brcmfmac` back into a hook; that was the original bug.

PROBING AT RESUME CANNOT WORK - do not reintroduce it as an "optimization".
Two independent failure modes were observed with the old probe-based hook:
(i) `iw dev link` returns exit 0 with "Not connected." on a wedged-but-
disconnected interface without any firmware round-trip, so it reports
"healthy" while the chip is dead; (ii) the firmware can die AFTER the probe
passes (chip answered at 20:50:07, wedged at 20:50:09 under NetworkManager's
reconnect load). So the post-resume hook reloads UNCONDITIONALLY (the
original inline hook's true intent), and a stale wedge is additionally caught
pre-suspend (`--pre-suspend`: probe with a real firmware round-trip - station
dump when associated, sudo scan otherwise - and reload only if degraded),
because a wedged chip BLOCKS suspend entry: `brcmf_pcie_pm_enter_D3` times
out and `PM: Some devices failed to suspend` aborts the sleep.

`maint/wifi-cycle-test` reproduces the wedge in seconds without a long lid
close: it arms an RTC alarm (`rtcwake -m no`), `systemctl suspend`s (so the
real systemd-sleep hooks run - NOT `rtcwake -m mem`, which bypasses them),
then greps the journal for hook output and checks health. A wedge can make
the machine fail to suspend at all, which also makes the D3-timeout symptom
directly observable from this script.

## Patched kernel loop (linux-omarchy is the boot kernel)

As of 2026-11-05 the machine boots patched `linux-omarchy` (Omarchy 4.5+):
when an Omarchy release bumps `linux-omarchy`, run
`~/build/linux-omarchy/rebuild-omarchy-patch.sh` (staged by
`./build/setup-patch.sh --omarchy`, clones `omacom-io/omarchy-pkgs` and
inserts both SPI patches into `source=()`), then reboot. Verify the patches
still apply (`--fuzz=0`) before building. The stock `linux` stack is kept
ONLY as a Limine fallback entry and its loop (`~/build/linux/rebuild-patch.sh`)
as the emergency fallback path.

IgnorePkg protects both stacks (`linux linux-headers linux-docs
linux-omarchy linux-omarchy-headers`) from `omarchy update`; the
`pre-refresh-pacman.d/keep-ignorepkg` hook survives pacman.conf rewrites.
See docs/macbookpro12-1-keyboard-kernel-patch.md (stock saga + the
2026-11 linux-omarchy addendum) before touching patches.
The `\\_SB` double-backslash in `apple-keyboard-spi.conf` is load-bearing -
never "fix" it to one backslash.
