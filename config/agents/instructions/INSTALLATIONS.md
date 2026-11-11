# Installing software on this machine

This applies to global/system-level installs only - a package manager
operating on this machine's state outside of a single project (a CLI tool,
a GUI app, a language runtime available on PATH everywhere). It does not
apply to project-local installs (`npm install` inside a repo, a `uv venv`,
`pip install` in an activated venv) - those follow whatever the project
itself uses.

This machine is Arch Linux running Omarchy, with user-scope config managed
by a home-manager flake (`omarchy-setup`). Before installing anything
globally, use this priority order:

1. **Arch official repos via `omarchy pkg add <name>`** - first choice.
   System layer, reproducible and declarative, rolls back cleanly with
   pacman. `omarchy pkg add` is just `pacman -S`; check the package exists
   in the repos first.

   Note: `omarchy pkg add` prompts for a sudo password over an interactive
   tty. An agent without a visible terminal (opencode/CLI) cannot run it -
   it fails with "sudo: a terminal is required to read the password". Route
   global installs through the user or their omarchy setup agent instead of
   attempting them from an agent shell.

   Note: a 404 (or a bogus "Exceeded the maximum allowed file size") from
   `stable-mirror.omarchy.org` during an install is a STALE SYNC DB, not a
   broken mirror. The mirror prunes superseded package files, so any package
   whose version moved since the last update 404s while its neighbours
   download fine.    `omarchy pkg add` cannot fix it - run `omarchy update`
   first, then retry. Diagnose by comparing the local version
   (`pacman -Si <pkg>`) against the live db (bsdtar needs a seekable
   file, so fetch then list):
   `curl -so /tmp/extra.db .../extra/os/x86_64/extra.db &&
    bsdtar -tf /tmp/extra.db | grep -E '^<pkg>-[0-9]'`
2. **AUR directly via `yay <name>`** - second choice, for packages with no
   Arch repo package. `omarchy pkg add` cannot reach the AUR, so use `yay`
   directly (e.g. blesh-git, waynergy). Still system layer.
   Note: `waynergy` (synergy client for Wayland) needs NO system config on
   this box - its `wlr` backend injects via Hyprland's virtual
   pointer/keyboard protocols, and CLI/unit config lives in HM
   (`config/waynergy/config.ini` + `waynergy.service`). Do not add uinput
   udev rules or groups unless the wlr backend ever stops working.
3. **Nix (`home.packages` in `home.nix`)** - last resort, only when the
   package isn't in the Arch repos or AUR at all, or when it needs
   user-scope pinning (e.g. treehouse, uv - both lack Arch packages). Runs
   through `./rebuild.sh`. For npm-published CLIs the same tier is
   reached via the pinned npm-global installs in the vendored dotfiles
   `vendor/dotfiles/home/skills/install-axi-family.sh` (e.g. lavish-axi;
   bump in dotfiles, then `git subtree pull`), which live in
   `~/.npm-global/bin`.

## mise-managed user-scope tools (outside this tier order)

Some CLIs on this box predate or sit outside the tier order because they are
version-manager installs in `$HOME`, not system packages: opencode, claude,
codex, gh, node, pi (see `~/.config/mise/config.toml`). Updating them is just
`mise up <tool>` and touches no system state.

Trap (observed 2026-10): `mise up opencode` resolved `latest` to a phantom
`2.0.32` (aqua backend serving a version with no GitHub release) and failed
with a 404. Always verify the real newest release first via the GitHub API
(`https://api.github.com/repos/anomalyco/opencode/releases/latest`) and then
pin explicitly: `mise install opencode@<that-version>`.

Record *why* a package landed at a lower tier right next to the
`home.packages` entry, `home.activation` block, `omarchy pkg add`, or
`yay` command - e.g. "no Arch package" or "needs user-scope pinning".
Future edits (including automated ones) need that reasoning to avoid
re-litigating the same tier decision or silently regressing a package to a
worse tier.

## Applying the two surfaces

- System layer: `./build/omarchy-setup.sh` (self-sudoes, idempotent).
- User layer: `./rebuild.sh` (home-manager switch against `flake.nix#archeus`).

Never run either on the user's behalf. Validate instead and tell the user
the change is ready to apply - see omarchy-setup's AGENTS.md for that rule
and why.