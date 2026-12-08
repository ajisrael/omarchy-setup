# home-manager, user scope ONLY. Omarchy owns the desktop (Hyprland config,
# Quickshell shell/bar, themes, terminal theme integration) and all of /etc;
# this module owns the disjoint $HOME surface: ssh, direnv, the composed
# .bashrc + tmux conf links, opencode JSONs, agent skills, and packages that
# are not in the Arch repos. Do not expand it into desktop-config generation.
# Exception: the foot transparency include is linked below (not foot.ini itself)
# because Omarchy regenerates foot.ini on theme changes and already includes it.
{ pkgs, config, treehousePackage, ... }:

let
  repo = "/home/ajisrael/omarchy-setup";

  # Nix's nodejs package defaults npm's global-install prefix to its own
  # /nix/store path, which is read-only - `npm install -g` fails with EACCES
  # under it unconditionally. Redirect global installs to a writable, stable
  # location instead (mirrors the macOS dotfiles repo).
  npmGlobalPrefix = "${config.home.homeDirectory}/.npm-global";
in

{
  home.username = "ajisrael";
  home.homeDirectory = "/home/ajisrael";
  home.stateVersion = "26.05";

  targets.genericLinux.enable = true;

  programs.home-manager.enable = true;

  # git config is deliberately NOT HM-managed: ~/.config/git/config is
  # hand-maintained on this box. Only the global excludes file is linked
  # (git reads ~/.config/git/ignore automatically, no config key needed).
  # It carries the per-project files used by tmux-sessionizer's
  # apply_session_config - machine/project local, never committed.

  # Key is named ~/.ssh/github (not a default identity file), so pin it to the
  # host - otherwise ssh only offers it when it is loaded into the agent.
  # enableDefaultConfig = false keeps home-manager from injecting its own
  # defaults; the "Host *" block below replicates them explicitly.
  programs.ssh = {
    enable = true;
    enableDefaultConfig = false;
    # Lab host entries live in the code-control repo (~/code/code-control),
    # not here - this repo is tracked for a personal box with no Proxmox lab, and
    # code-control must stay agnostic of omarchy-setup. The dependency is
    # deliberately one-way: omarchy-setup knows the path, the repo does not.
    #
    # This MUST live here rather than as an `Include` line appended to
    # ~/.ssh/config: programs.ssh owns that file with force = true, so a manual
    # edit is erased on the next ./rebuild.sh. `includes` is rendered by HM at
    # the top of the generated file, ahead of the "Host *" block below.
    includes = [ "~/code/code-control/ssh/config" ];
    settings = {
      "*" = {
        ForwardAgent = false;
        AddKeysToAgent = "no";
        Compression = false;
        ServerAliveInterval = 0;
        ServerAliveCountMax = 3;
        HashKnownHosts = false;
        UserKnownHostsFile = "~/.ssh/known_hosts";
        ControlMaster = "no";
        ControlPath = "~/.ssh/master-%r@%n:%p";
        ControlPersist = "no";
      };
      "github.com" = {
        HostName = "github.com";
        User = "git";
        IdentityFile = "~/.ssh/github";
        IdentitiesOnly = true;
      };
    };
  };

  # treehouse comes from its own flake input (not nixpkgs) - consumed by
  # tmux-sessionizer-treehouse for the worktree pool (see config/tmux/).
  # btop is omarchy's; uv is not in the Arch repos.
  # (the pi coding agent binary is mise-managed, outside both layers; its
  # config is linked below.)
  home.packages = [ pkgs.uv treehousePackage ];

  # direnv: environment switcher. The bash hook is NOT auto-injected (HM does
  # not own .bashrc via programs.bash here) - config/bash/bashrc-personal
  # sources `direnv hook bash` explicitly. nix-direnv can be enabled when wanted.
  programs.direnv = {
    enable = true;
    silent = true;
  };

  # tmux-sessionizer scripts on PATH so prefix-f / C-f resolve them; the npm
  # global prefix (installAxi activation below) gives the pinned axi-family
  # CLIs (lavish) their bin dir.
  home.sessionPath = [
    "/home/ajisrael/omarchy-setup/config/tmux/tmux-scripts"
    "${npmGlobalPrefix}/bin"
    # titan-tag: user-scope Flutter SDK (manual install, not packaged)
    "${config.home.homeDirectory}/development/flutter/bin"
  ];
  # Shared by bash and zsh through hm-session-vars.sh (both rc files source it).
  home.sessionVariables = {
    # titan-tag: user-scope Android SDK
    ANDROID_SDK_ROOT = "${config.home.homeDirectory}/Android/Sdk";
    ANDROID_HOME = "${config.home.homeDirectory}/Android/Sdk";
  };

  # Live-editable configs: plain files in the repo, symlinked into $HOME.
  # Editing the file in place is instantly picked up - no re-switch needed.
  home.file = let
    link = path:
      config.lib.file.mkOutOfStoreSymlink "${repo}/config/${path}";
    # Portable files shared with the macOS dotfiles repo, vendored by
    # `git subtree` at vendor/dotfiles (never edited here - change dotfiles
    # and `git subtree pull`; see AGENTS.md).
    vendored = path:
      config.lib.file.mkOutOfStoreSymlink "${repo}/vendor/dotfiles/home/${path}";
  in {
    ".ssh/config".force = true; # programs.ssh generates it
    ".bashrc" = {
      source = link "bash/bashrc";
      force = true; # composed over omarchy's env-bootstrap + rc; clobbers the seeded copy
    };
    # Composed: sources tmux.base.conf (the user's dotfiles tmux.conf,
    # vendored) then layers this machine's theming/clipboard overlay. The base
    # is resolved next to the link (#{d:current_file}), so it needs its own.
    ".config/tmux/tmux.conf" = {
      source = link "tmux/tmux.conf";
      force = true;
    };
    # config/tmux/tmux.base.conf is a repo symlink to the vendored dotfiles
    # home/tmux.conf, so the overlay also loads straight from the repo.
    ".config/tmux/tmux.base.conf".source = link "tmux/tmux.base.conf";
    # This box's project search list for the vendored tmux-sessionizer
    # (without it the script falls back to the Mac's list).
    ".config/tmux-sessionizer/search-dirs".source = link "tmux-sessionizer/search-dirs";
    # nvim is the user's kickstart.nvim fork, a git submodule at config/nvim
    # (shared with the macOS dotfiles repo), linked as a whole directory so
    # live edits apply instantly. force clobbers an omarchy-nvim-seeded
    # ~/.config/nvim on a fresh box. Inside the fork,
    # lua/config/omarchy-theme.lua keeps `omarchy theme set` working.
    ".config/nvim" = {
      source = link "nvim";
      force = true;
    };
    ".config/git/ignore".source = link "git/ignore";
    # foot reads this small override from its user-owned foot.ini. Omarchy
    # regenerates foot.ini on theme changes, so this is the one terminal-adjacent
    # file home-manager owns; the palette itself stays theme-generated.
    ".config/foot/transparency.ini" = {
      source = link "foot/transparency.ini";
      force = true; # replaces the existing hand-maintained copy on first switch
    };
    # User template for the generated themed foot.ini. omarchy-theme-set-foot
    # reads alpha from that generated file when it OSC-retints running windows,
    # so theme switches keep the translucency instead of snapping back opaque.
    ".config/omarchy/themed/foot.ini.tpl" = {
      source = link "omarchy/themed/foot.ini.tpl";
      force = true;
    };
    # Omarchy runs theme-set hooks after every `omarchy theme set`. OpenCode v2
    # does not notice OSC palette retints through foot/tmux, so this sends
    # SIGUSR2 to interactive TUI processes only. The service and pty daemon are
    # excluded by the script itself; it is fail-open and logs to
    # ~/.local/state/omarchy/hooks/opencode-theme-refresh.log.
    ".config/omarchy/hooks/theme-set.d/opencode-theme-refresh.hook" = {
      source = link "omarchy/hooks/theme-set.d/opencode-theme-refresh.hook";
      force = true;
    };
    # hyprland personal override stubs (Phase 5): input.lua (touchpad feel),
    # monitors.lua (eDP-1 scale 1.6). Plain files - omarchy owns everything
    # else under ~/.config/hypr/; these two replace its seeded stubs.
    ".config/hypr/input.lua" = {
      source = link "hypr/input.lua";
      force = true;
    };
    ".config/hypr/monitors.lua" = {
      source = link "hypr/monitors.lua";
      force = true;
    };
    # Personal keybindings (SUPER+CTRL+ALT+S lid-sleep toggle). Same pattern
    # as input.lua/monitors.lua: replaces omarchy's seeded stub (kept as
    # bindings.lua.pre-repo on first link).
    ".config/hypr/bindings.lua" = {
      source = link "hypr/bindings.lua";
      force = true;
    };
    # ble.sh line editor config (autosuggestions + syntax highlighting).
    # init.sh is ble.sh's stock config path (~/.config/blesh/init.sh), loaded by
    # ble.sh itself at attach; wired from the tail of config/bash/bashrc-personal.
    ".config/blesh/init.sh".source = link "blesh/init.sh";
    # zsh (login shell): the user's shared dotfiles zshrc + this machine's
    # hooks it sources from ~/.config/zsh/ (pre-omz.zsh before oh-my-zsh,
    # local.zsh after), and a p10k wrapper that maps the shared prompt onto
    # ANSI colours. ~/.zshrc resolves its personal.zsh next to its real
    # (vendored) location.
    ".zshrc" = {
      source = vendored "zsh/zshrc";
      force = true;
    };
    ".p10k.zsh".source = link "zsh/p10k.zsh";
    ".config/zsh/pre-omz.zsh".source = link "zsh/pre-omz.zsh";
    ".config/zsh/local.zsh".source = link "zsh/omarchy.zsh";
    # oh-my-zsh only loads custom themes/plugins from $ZSH_CUSTOM: point it
    # at the pacman-owned copies (AUR zsh-theme-powerlevel10k, extra
    # zsh-autosuggestions / zsh-syntax-highlighting). Dangling until those
    # packages are installed (build/omarchy-setup.sh prerequisites).
    ".local/share/oh-my-zsh-custom/themes/powerlevel10k".source =
      config.lib.file.mkOutOfStoreSymlink "/usr/share/zsh-theme-powerlevel10k";
    ".local/share/oh-my-zsh-custom/plugins/zsh-autosuggestions".source =
      config.lib.file.mkOutOfStoreSymlink "/usr/share/zsh/plugins/zsh-autosuggestions";
    ".local/share/oh-my-zsh-custom/plugins/zsh-syntax-highlighting".source =
      config.lib.file.mkOutOfStoreSymlink "/usr/share/zsh/plugins/zsh-syntax-highlighting";
    # Lid sleep override: toggle script + the user unit it starts/stops
    # (systemd-inhibit handle-lid-switch). Needs the logind drop-in from
    # build/omarchy-setup.sh to have any effect. The unit is declarative and
    # started on demand by ~/.local/bin/lid-sleep (never enabled, so a reboot
    # always returns to closing-the-lid-suspends).
    ".local/bin/lid-sleep".source = link "bin/lid-sleep";
    # AC power stay-awake watcher: flips Omarchy's idle stay-awake flag while
    # plugged in (config/bin/ac-stay-awake + ac-stay-awake.service below).
    ".local/bin/ac-stay-awake".source = link "bin/ac-stay-awake";
    # Click-to-jump for opencode attention toasts (opencode-notify above):
    # switches the attached tmux client to the toast's window and raises the
    # foot window showing that client. Invoked detached by Omarchy's
    # notification daemon, exec'd from the toast's omarchy-exec hint.
    ".local/bin/omarchy-notification-jump".source = link "bin/omarchy-notification-jump";
    # Permission-toast responder: the accept/reject menu behind permission
    # toasts (opencode-notify bakes it as the toast's click command). Accept
    # POSTs {"response":"once"} and Reject {"response":"reject"} to the
    # opencode server the plugin hands over on the exec command line; Jump
    # falls through to omarchy-notification-jump.
    ".local/bin/omarchy-permission-menu".source = link "bin/omarchy-permission-menu";
    # SUPER + click on a link in a foot + tmux pane opens it (bound in
    # config/hypr/bindings.lua; maps the pointer to the tmux cell under it).
    ".local/bin/open-link-under-cursor".source = link "bin/open-link-under-cursor";
    # OpenCode Go usage for the omarchy.agents bar panel: the collector writes
    # ~/.local/state/omarchy/agents/usage/opencode.json (the panel discovers
    # it on its own), refreshed by the declarative user timer. No packaged
    # omarchy-agent-usage-* collector covers opencode, and the update script
    # only scans the read-only package bin, so this runs standalone.
    ".local/bin/omarchy-agent-usage-opencode".source = link "bin/omarchy-agent-usage-opencode";
    # opencode: force-clobbers the stock omarchy seeds with the real configs
    # (permissions, theme, vim plugin). cli.json is the terminal/TUI
    # half (theme.name=system + mode=dark, vim plugin, diffs, session UI); it is
    # separate from opencode.json and now tracked here too. Config reloads live;
    # node_modules/ next to these are runtime state.
    ".config/opencode/opencode.json" = {
      source = link "opencode/opencode.json";
      force = true;
    };
    ".config/opencode/cli.json" = {
      source = link "opencode/cli.json";
      force = true;
    };
    # opencode toast plugin: desktop attention notifications through Omarchy's
    # notification daemon (permission asks, questions, errors, idle). Each
    # toast bakes an omarchy-exec click command -> omarchy-notification-jump
    # (below), so clicking a toast opens that session's tmux window. Global
    # plugins auto-discover from ~/.config/opencode/plugins/ - restart
    # opencode to pick up edits.
    ".config/opencode/plugins/omarchy-notify.ts".source = link "opencode/plugins/omarchy-notify.ts";
    # pi coding agent: Zen's free-model gateway 429s every request that does
    # not carry the official-client header fingerprint (FreeUsageLimitError),
    # so the provider override injects them. Only this file is linked -
    # auth.json, models-store.json, settings.json and sessions/ stay
    # unmanaged runtime state next to it.
    ".pi/agent/models.json" = {
      source = link "pi/models.json";
      force = true;
    };
    # Agent skills: gh-axi / chrome-devtools-axi / lavish / tasks-axi /
    # quota-axi - vendored, pinned versions. Each repo copy
    # (config/skills/<name>/SKILL.md) is regenerated from its pinned npm
    # package by the installAxi activation below, then linked here so this
    # box's harnesses pick it up. ~/.agents/skills is the generic convention
    # (opencode, codex, etc.); ~/.claude/skills is Claude Code's.
    ".agents/skills/gh-axi/SKILL.md".source = link "skills/gh-axi/SKILL.md";
    ".claude/skills/gh-axi/SKILL.md".source = link "skills/gh-axi/SKILL.md";
    ".agents/skills/chrome-devtools-axi/SKILL.md".source = link "skills/chrome-devtools-axi/SKILL.md";
    ".claude/skills/chrome-devtools-axi/SKILL.md".source = link "skills/chrome-devtools-axi/SKILL.md";
    ".agents/skills/lavish/SKILL.md".source = link "skills/lavish/SKILL.md";
    ".claude/skills/lavish/SKILL.md".source = link "skills/lavish/SKILL.md";
    ".agents/skills/tasks-axi/SKILL.md".source = link "skills/tasks-axi/SKILL.md";
    ".claude/skills/tasks-axi/SKILL.md".source = link "skills/tasks-axi/SKILL.md";
    ".agents/skills/quota-axi/SKILL.md".source = link "skills/quota-axi/SKILL.md";
    ".claude/skills/quota-axi/SKILL.md".source = link "skills/quota-axi/SKILL.md";
    # Claude Code statusline (vendored dotfiles): model | cwd | git branch
    # counts | ctx-window usage, ANSI 0-15 accents that follow the terminal
    # theme. ~/.claude/settings.json stays unmanaged runtime state (alfred
    # rewrites it) - its statusLine block pointing at this path is added by
    # hand.
    ".claude/statusline-command.sh".source = vendored "claude/statusline-command.sh";
    # Global agent context: the vendored dotfiles home/AGENTS.md and
    # COMMITS.md (shared with the Mac), plus this machine's own
    # INSTALLATIONS.md. Unlike the dotfiles repo this only wires opencode
    # (no claude/codex) until plan Phase D.
    # ~/.config/opencode/AGENTS.md is opencode's global agent file; the
    # ~/.agents/instructions/ docs are referenced from it and from AGENTS.md.
    ".config/opencode/AGENTS.md".source = vendored "AGENTS.md";
    ".agents/instructions/INSTALLATIONS.md".source = link "agents/instructions/INSTALLATIONS.md";
    ".agents/instructions/COMMITS.md".source = vendored "instructions/COMMITS.md";
    # Waynergy, the Wayland synergy client: only config.ini is linked; the
    # tls/hash dir (server cert pins) stays unmanaged runtime state next to it.
    # The binary itself is AUR-only (yay, system layer) - wlr backend injects
    # via Hyprland's virtual pointer/keyboard, no uinput privileges needed.
    ".config/waynergy/config.ini".source = link "waynergy/config.ini";
    # macOS-primary keycode map (kVK+8) - see config/waynergy/xkb_keymap.
    ".config/waynergy/xkb_keymap".source = link "waynergy/xkb_keymap";
  };

  # Pin the axi-family CLIs (kunchenguid's agent-ergonomic wrappers) to an
  # exact, reviewed npm version and install them globally, instead of letting
  # their own documented `npx -y <pkg>` skill instructions re-fetch unpinned
  # from the npm registry on every agent invocation. Bumping a version is a
  # deliberate, reviewed edit to the vendored dotfiles
  # home/skills/install-axi-family.sh (shared with the Mac - bump it in
  # dotfiles and `git subtree pull`). It writes each SKILL.md into THIS
  # repo's config/skills (its third argument), so the vendored tree is never
  # modified. Run it directly to debug - `bash
  # vendor/dotfiles/home/skills/install-axi-family.sh <npm> <jq> config/skills` -
  # without going through a full rebuild switch). Idempotent: only reinstalls
  # when the installed version doesn't match the pin. Also regenerates each
  # package's local skills/<name>/SKILL.md from its own shipped copy on every
  # run, and home.file above links it into the harness skill dirs.
  home.activation.installAxi = config.lib.dag.entryAfter [ "writeBoundary" ] ''
    export NPM_CONFIG_PREFIX="${npmGlobalPrefix}"
    $DRY_RUN_CMD ${pkgs.bash}/bin/bash "${repo}/vendor/dotfiles/home/skills/install-axi-family.sh" \
      "${pkgs.nodejs}/bin/npm" "${pkgs.jq}/bin/jq" "${repo}/config/skills"
  '';

  # User systemd units, generated and enabled declaratively by home-manager
  # (no manual `systemctl --user enable` needed on switch). These replace the
  # earlier raw unit-file links in home.file.
  systemd.user.enable = true;
  systemd.user.services.lid-awake = {
    Unit.Description = "Lid-close suspend inhibitor (agents keep working with lid closed)";
    Service = {
      Type = "simple";
      ExecStart = "/usr/bin/systemd-inhibit --what=handle-lid-switch sleep infinity";
    };
  };
  systemd.user.services.opencode-usage = {
    Unit.Description = "Refresh OpenCode Go usage record for the omarchy.agents panel";
    Service = {
      Type = "oneshot";
      ExecStart = "%h/.local/bin/omarchy-agent-usage-opencode";
    };
  };
  systemd.user.timers.opencode-usage = {
    Unit.Description = "Refresh OpenCode Go usage every 15 minutes for the omarchy.agents panel";
    Timer = {
      OnBootSec = "2min";
      OnUnitActiveSec = "15min";
    };
    Install.WantedBy = [ "timers.target" ];
  };
  # Stay awake and unlocked while on AC power (auto-starts at login). The
  # script only sets Omarchy's stay-awake flag when the charger is in, removes
  # it when power leaves - on battery, normal screensaver/auto-lock resume.
  systemd.user.services.ac-stay-awake = {
    Unit.Description = "Stay awake and unlocked while on AC power";
    Service = {
      Type = "simple";
      ExecStart = "%h/.local/bin/ac-stay-awake";
      Restart = "on-failure";
      RestartSec = "2";
    };
    Install.WantedBy = [ "default.target" ];
  };
  # Waynergy: connect to the synergy server and inject its input into Hyprland
  # via wlroots virtual pointer/keyboard protocols. Kept as a user service so
  # the secondary screen is always reachable; log via journalctl --user -u waynergy.
  systemd.user.services.waynergy = {
    Unit.Description = "Synergy client for Wayland (Hyprland input injection)";
    Service = {
      Type = "simple";
      ExecStart = "/usr/bin/waynergy";
      Restart = "always";
      RestartSec = "3";
    };
    Install.WantedBy = [ "graphical-session.target" ];
  };
}
