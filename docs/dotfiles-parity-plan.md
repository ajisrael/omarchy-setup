# Dotfiles Parity Plan - Shared Configs, zsh, and Agent Tooling

Status: **in progress** (written 2026-11-11). Phases B, E3, E2 and V done; E1 awaiting install + chsh.

Goal: bring omarchy-setup up to the improvements `~/dotfiles` gained since
this repo was scaffolded (2026-08-24), switch the interactive shell to
oh-my-zsh + Powerlevel10k, and run the user's own tmux and neovim configs -
without losing the theming `omarchy theme set` provides out of the box.

Chosen direction:

- **Subtree-vendor dotfiles** (`vendor/dotfiles`) as the single source of
  truth for portable configs. Shared files become platform-aware upstream in
  dotfiles; each machine adds a small overlay. Rejected: linking into a
  separate `~/dotfiles` clone (omarchy-setup stops being self-contained) and
  hand-copying (the cause of the drift this plan fixes). dotfiles already
  supports being vendored: ADR 0002, `audit.sh` takes a repo-root `$1`, and
  `verify.sh` is written to be layered on.
- **Powerlevel10k** as the prompt (shared `p10k.zsh`), not Omarchy's
  starship config.

## Situation at time of writing

| | |
|---|---|
| omarchy-setup scaffolded | 2026-08-24 (from dotfiles) |
| dotfiles commits since | ~40 |
| `flake.lock` | nixpkgs 2026-08-22, home-manager 2026-08-24 (unstable) |
| HM generations | 13, never pruned; `/nix/store` 3.6G |
| mise | stale versions of claude/codex/opencode/pi/gh/node kept |
| Shell | bash + Omarchy rc + ble.sh + starship |
| tmux | Omarchy default conf + personal section (`config/tmux/tmux.conf`) |
| nvim | kickstart fork vendored at `config/nvim` (pristine @ a081e22 + 4 local commits) |
| Claude Code | not wired: no `~/.claude/CLAUDE.md`, `settings.json` is `{"theme":"dark"}` |

## Verified findings (2026-11-11)

### What dotfiles has that this repo lacks

- **`verify.sh`** - post-rebuild smoke test (PATH, pinned npm globals,
  symlinks, tmux loads on a throwaway socket, sessionizer hand-off and
  `# pane:` layout regression tests). Nothing equivalent here.
- **Sessionizer lib rewrite** - `# pane: <right|below> [size] [dir=] [title=]`
  splits; panes laid out before commands are typed; shellcheck-clean.
- **Sessionizer hand-off fix** - attach vs switch keyed on
  `tmux list-clients`, not `$TMUX` (fixes "open terminal failed: not a
  terminal"). Both `tmux-sessionizer` and `-treehouse` here still use the
  old `$TMUX`/`pgrep` logic.
- **Treehouse `new` branch picker** (fzf, marks branches held by worktrees).
- **tmux** - `f`/`W` via `display-popup -E`; pane-title `pane-border-format`;
  `set-hook -ag`.
- **Skills** - `update-software` (+ `audit.sh`), `worktree-cleanup`
  (+ `review-worktrees.sh`), `adr` (+ `docs/adr/`), `no-mistakes`.
- **`prune.sh`** - generation pruning + GC.
- **bashrc** sources `hm-session-vars.sh`, so `home.sessionPath` is the one
  PATH source (here it is duplicated by hand).
- **Pins** - gh-axi 0.1.40 (here 0.1.35), chrome-devtools-axi 0.1.42
  (0.1.34), lavish-axi 0.1.88 (0.1.82), quota-axi 0.1.62 (0.1.57).
- **Global AGENTS.md** - per-worktree server-port rule, ADR pointer.
  (This repo's copy has a `pkill -f` rule dotfiles lacks - send it upstream.)
- **Claude Code wiring** - `CLAUDE.md`/codex `AGENTS.md` links, settings
  with deny rules, statusline.
- **Tooling** - shellcheck, actionlint, no-mistakes (here: listed as a
  `yay -S no-mistakes-bin` prerequisite in `build/omarchy-setup.sh` but not
  installed), acpx.

### Local issues found

- **uv is installed twice**: `home.packages` and Omarchy's mise tools
  (`/etc/mise/conf.d/omarchy-tools.toml`, 0.13.7). Violates the "never both"
  placement rule; Omarchy now provides it, so drop the HM copy.
- **Flutter/Android lines (`titan-tag`)** were appended to the composed
  `config/bash/bashrc` instead of a personal fragment.

### How Omarchy theming reaches each surface

| Surface | Mechanism | Constraint for our configs |
|---|---|---|
| Terminal (foot/ghostty) | `omarchy theme set` rewrites the 16-colour ANSI palette | Untouched - the foundation for everything below |
| Prompt | Starship config with named colours only; no generated prompt template | Use ANSI 0-15 only. `p10k.zsh` mostly does; ~16 fixed greys (240/244/250/254/255) must be remapped to 8/7/15 |
| tmux | `omarchy-theme-set-tmux` (called unconditionally from `omarchy-theme-set`) pushes `window-style`, `cursor-colour`, env, and per-pane OSC palettes into the live server | Works with any tmux.conf. Only hardcoded hex in the status bar breaks it - use named colours (`blue`, `brightblack`, `default`) |
| nvim | `~/.local/state/omarchy/current/theme/neovim.lua` | Already consumed by `lua/config/omarchy-theme.lua` (live reload) - that module must travel with the fork |

Rule: **ANSI/named colours, never hex**, in any shared config this machine
runs.

### Package placement (zsh stack)

| Package | Source | Layer |
|---|---|---|
| zsh, zsh-autosuggestions, zsh-syntax-highlighting | extra | `omarchy pkg add` |
| oh-my-zsh, powerlevel10k | not in repos | `yay` (AUR; verify exact names at install time) |
| starship, eza, zoxide | extra, already installed | keep (Omarchy's) |

### Deliberately not ported

Hardcoded Tokyo Night palettes (tmux status, Claude theme, btop), all
macOS-only machinery (Homebrew, podman, sdkman, IntelliJ, Plash, hammerspoon,
iTerm, docker shims, nvm lazy-load), npm-pinned opencode (Omarchy's mise
owns it here), herdr config.

## Execution plan

Order: B -> E3 -> E2 -> V -> E1 -> C -> D. Phase A items that remain
machine-local can land any time. Every phase: validate (`nix flake check`,
throwaway tmux socket, `verify.sh`), then hand back - the user runs
`./rebuild.sh` / `./build/omarchy-setup.sh`.

### Phase A: Local hygiene (anytime, low risk)

1. Drop `pkgs.uv` from `home.packages` (Omarchy's mise provides it).
2. Move the `titan-tag` Flutter/Android lines out of `config/bash/bashrc`
   into a personal fragment (later: the zsh overlay).
3. Global AGENTS.md: send the `pkill -f` rule upstream to dotfiles.

Sessionizer, tmux binding, axi pin and AGENTS.md parity items are NOT
hand-ported - they arrive with Phase V.

### Phase B: Safety net

**Done 2026-11-11** (steps 4-7 committed; `omarchy pkg add shellcheck
actionlint` is the user's step). Step 4 shipped without the zsh checks,
which land with E1.

4. `verify.sh` (Linux): port dotfiles' structure and checks, plus:
   - `hyprctl configerrors` empty;
   - `waynergy`, `ac-stay-awake`, `opencode-usage.timer` active;
   - `uname -r` carries the local pkgrel, `applespi` loaded;
   - IgnorePkg holds both kernel stacks;
   - HM links (hypr, opencode, skills, tmux, nvim) resolve into the repo;
   - after E1: `zsh -ic` and `bash -ic` both resolve tmux-sessionizer,
     treehouse, the npm-global axi bins, mise tools.
   Structured so it can call `vendor/dotfiles/verify.sh`-style shared checks
   once Phase V lands.
5. `prune.sh` (no root needed): trim HM generations to last N,
   `nix-collect-garbage`, `mise prune`.
6. bashrc: source `hm-session-vars.sh`; drop the hand-duplicated PATH line.
7. `omarchy pkg add shellcheck`; actionlint from repos if present, else
   `yay`. `verify.sh` shellchecks the repo's scripts.

### Phase E3: nvim as a submodule of the user's fork

**Done 2026-11-11.** a081e22 was a pre-history-rewrite hash; the vendored
base matched the fork's master `729e125` exactly (minus `.github/` and
`doc/tags`). Fork master fast-forwarded to `5e32eed` with four guarded
commits (stylua via conform; gopls only with a Go toolchain - Go is now
installed here, so it is enabled and installs fine; Linux-only OSC 52
clipboard; Omarchy theme pipeline with an unchanged tokyonight path off
Omarchy). `lua/custom/plugins/image.lua` was NOT carried over: it was dead
code (`require 'custom.plugins'` is commented out and the file returned a
lazy.nvim spec this vim.pack config never reads). Mac: bump dotfiles'
`home/config/nvim` pointer to pick these up.

8. Confirm a081e22 is in the user's kickstart.nvim fork history.
9. Upstream the 4 local commits into the fork, each guarded so the Mac is
   unaffected:
   - `omarchy-theme.lua` - active only when the Omarchy state file exists;
     falls back to tokyonight (the Mac's current look);
   - OSC52/wl-copy clipboard - only when `wl-copy` exists / on Wayland;
   - stylua-via-conform fix; gopls disable (or make per-machine).
10. Replace `config/nvim` with a submodule of the fork (same as dotfiles);
    HM link unchanged. Verify `omarchy theme set` still live-reloads.

### Phase E2: The user's tmux config

**Done 2026-11-11, without dotfiles changes.** Instead of making the shared
file platform-aware upstream (step 11), this machine composes: its
`tmux.conf` sources a verbatim copy of dotfiles' `home/tmux.conf`
(`tmux.base.conf`) and overrides only what differs - named colours for every
hex option, tmux-256color + RGB, `focus-events`, `set-clipboard on` + wl-copy
`y`, `prefix T`. Verified on a throwaway server, including a live
`omarchy-theme-set-tmux` run (window/cursor colours applied, bar stays on
named colours). Step 11 is only worth revisiting if the Mac wants any of it.

11. Upstream in dotfiles: split `home/tmux.conf` into a base + a sourced
    colours file (Tokyo Night hex stays the Mac's file); clipboard via
    `set-clipboard on` (OSC52) with `if-shell` for `pbcopy` vs `wl-copy`;
    review `default-terminal`/`Tc` vs tmux-256color for foot.
12. Here: colours overlay with named colours only; Omarchy-only bindings
    (`prefix T` -> `tmux-my-notes`) in a local overlay. Omarchy's
    `C-Space` prefix, `M-1..9`, `M-Enter` splits and `prefix ?` cheat
    sheet are dropped (decided 2026-11-11: none kept).
13. Validate on `tmux -L verify-$$`, including a live `omarchy theme set`
    round-trip (status bar + pane palettes follow).

### Phase V: Vendor dotfiles

**Done 2026-11-11** at dotfiles `b8375ae`, after four upstream commits
(sessionizer search-dirs file, `TMUX_MY_TODOS_DIR`, the `pkill` rule in
global AGENTS.md, axi skill wording). Wired by links, nothing copied:
relative symlinks in `config/tmux/` (base + sessionizer family, keeping the
single tmux-scripts PATH entry so live tmux servers survive), `vendored`
HM links for AGENTS.md/COMMITS.md, and the vendored
`install-axi-family.sh` as the pin source (it writes SKILL.md into local
`config/skills`, so the vendor tree is never modified). The vendored nvim
gitlink is registered `update = none`. Skills beyond the axi family (adr,
worktree-cleanup, update-software, no-mistakes) and the ADR (step 17) are
left to Phase C.

14. `git subtree add --prefix vendor/dotfiles <dotfiles> master --squash`.
15. Repoint HM links at vendored portable files: tmux-scripts (sessionizer
    family, keeping this box's search dirs and `~/.todos` via config, not
    edits), skills (axi family, adr, worktree-cleanup, update-software,
    no-mistakes), global AGENTS.md + instructions, tmux base.
    Machine-specific `INSTALLATIONS.md` stays local.
16. Whatever must differ per machine is pushed upstream as a hook/overlay
    point (env var, sourced optional file) rather than edited in the vendored
    tree. Updates: `git subtree pull --prefix vendor/dotfiles ... --squash`.
17. ADR: record the subtree decision.

### Phase E1: zsh + oh-my-zsh + Powerlevel10k

**Repo side done 2026-11-11** (dotfiles `c537173`: pre-omz/local hooks,
relative personal.zsh, nvm/direnv guards; omarchy-setup `config/zsh/`).
Tested before install in a throwaway HOME with nixpkgs' zsh/omz/p10k/plugins
under a pty: clean startup, all tools, Omarchy functions. Found and fixed:
omz's `ga` alias broke Omarchy's `ga()` worktree function. Packages are
AUR `oh-my-zsh-git` + `zsh-theme-powerlevel10k` (not the out-of-date
`-git`). Pending user steps: install packages, `./rebuild.sh`, `./verify.sh`
zsh section green, `chsh -s /usr/bin/zsh`. Then drop ble.sh +
`config/blesh` (kept until the switch is confirmed, for easy rollback).

18. System layer: `omarchy pkg add zsh zsh-autosuggestions
    zsh-syntax-highlighting`; `yay` oh-my-zsh + powerlevel10k. `chsh -s
    /usr/bin/zsh` documented as a user step in `build/omarchy-setup.sh`.
19. Upstream in dotfiles: make `zshrc`/`personal.zsh` platform-aware
    (sdkman, nvm, brew, podman blocks guarded or moved to a mac overlay);
    remap p10k's fixed greys to ANSI 8/7/15.
20. Here: `config/zsh/omarchy.zsh` overlay providing what Omarchy's bash rc
    gives today - `mise activate zsh`, `zoxide init zsh`,
    `/usr/share/fzf/key-bindings.zsh`, direnv, `hm-session-vars.sh`, and
    Omarchy's `aliases`/`functions`/`fns/*` sourced as-is (test each under
    zsh: eza `ls`, `zd`, `ff`, `tdl`/`tsl`, `ga`/`gd`, `ssh` reconnect).
    `bindkey -s '^f'` replaces bash's `bind -x`. HM links `.zshrc` and
    `.p10k.zsh`.
21. Login env needs nothing: Arch's `/etc/zsh/zprofile` sources
    `/etc/profile` -> `/etc/profile.d/omarchy.sh` -> `env-bootstrap`.
22. Keep `.bashrc` HM-managed (scripts, `bash -ic`). Drop ble.sh +
    `config/blesh` link. Claude Code snapshots the login shell: keep any
    helper functions double-underscore-prefixed (dotfiles' `__load_nvm`
    lesson).
23. Update AGENTS.md "HM owns .bashrc" text and README.

### Phase C: Agent tooling

24. `update-software` for this box: audit flake inputs, treehouse, axi pins,
    no-mistakes, and `linux-omarchy` vs the last patched build (the update
    that matters most here); drop Homebrew/podman/IntelliJ sections. Prefer
    extending the vendored `audit.sh` via its `$1` root over forking it.
25. `yay -S no-mistakes-bin`; link its skill.
26. Treehouse: flake input -> `pkgs/treehouse.nix` (from the vendored copy);
    drops the `overrideAttrs { doCheck = false; }` workaround.
27. `adr` skill + `adr-tools`; init `docs/adr/` here; back-fill:
    linux-omarchy as boot kernel, wifi auto-hook removal, HM scope boundary,
    dotfiles subtree vendoring.
28. `nix flake update` (first run of the new skill).

### Phase D: Claude Code as a first-class harness

29. Link global AGENTS.md to `~/.claude/CLAUDE.md` and `~/.codex/AGENTS.md`;
    link skills into `~/.claude/skills` as directories.
30. HM-manage `~/.claude/settings.json`: deny rules (`tmux kill-server`,
    `killall tmux`, `Read(*.env)`), vim editor mode, statusline with
    ANSI-only colours. Permission mode: **auto mode** for everything, plus
    `ask` rules for removals/destructive actions (`rm`, `git reset --hard`,
    `git clean`, `git push --force`, `git branch -D`, `treehouse` removal,
    `systemctl disable/stop`, package removal, etc.). Decided 2026-11-11.
31. Stretch: Claude Code `Notification` hook -> `omarchy-notification-send`
    + `omarchy-notification-jump`, matching opencode's click-through toasts.

## Open decisions

- acpx: port or skip (unused on this box so far).

Decided 2026-11-11: Claude Code runs auto mode with `ask` rules for
destructive actions (Phase D); no Omarchy tmux bindings are kept (Phase E2).

## Rollback story

- Shell: `chsh -s /bin/bash`; `.bashrc` stays managed throughout.
- tmux/nvim/zsh links: HM generations (`home-manager generations`, activate
  a previous one) or `git revert` + `./rebuild.sh`.
- Vendoring: `git rm -r vendor/dotfiles` + revert link changes; the subtree
  is squashed, so history stays small.
