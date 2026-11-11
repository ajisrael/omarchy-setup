#!/usr/bin/env bash
# shellcheck disable=SC2088  # '~/...' in messages is display text, not a path
# Smoke-tests the environment the two apply surfaces are supposed to produce
# (./build/omarchy-setup.sh for the system layer, ./rebuild.sh for the
# home-manager user layer): PATH binaries, pinned npm globals, HM links,
# deployed /etc files, user services, the patched kernel, and a few
# functional checks (tmux config loads, sessionizer lays out a session).
#
# Entirely read-only - safe to run in a brand-new terminal before closing the
# one you rebuilt from, so a broken rebuild is caught while the last-known-good
# shell is still open. It never applies anything; FAILs name the fix.
#
# Not a replacement for `nix flake check` (that validates the build before you
# apply it); this validates the result after you did. Modeled on
# ~/dotfiles/verify.sh, plus the checks specific to this MacBookPro12,1 box.
set -uo pipefail

DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"

red=$'\e[1;31m'; grn=$'\e[1;32m'; yel=$'\e[1;33m'; end=$'\e[0m'
pass_count=0; fail_count=0; warn_count=0
pass() { printf "${grn}PASS${end}  %s\n" "$1"; pass_count=$((pass_count + 1)); }
fail() { printf "${red}FAIL${end}  %s\n" "$1"; fail_count=$((fail_count + 1)); }
warn() { printf "${yel}WARN${end}  %s\n" "$1"; warn_count=$((warn_count + 1)); }
section() { printf "\n${grn}== %s ==${end}\n" "$1"; }
# check <pass-msg> <fail-msg> <test args...>: one PASS or FAIL from a test.
check() { local ok="$1" ko="$2"; shift 2; if "$@"; then pass "$ok"; else fail "$ko"; fi; }

scratch="$(mktemp -d "${TMPDIR:-/tmp}/omarchy-verify.XXXXXX")"
trap 'rm -rf "$scratch"' EXIT

# ---------------------------------------------------------------------------
section "PATH binaries"

# System layer (pacman/AUR), Omarchy's mise tools, and HM's nix profile.
for bin in omarchy hyprctl nix home-manager mise tmux git rg fd fzf jq lazygit nvim eza zoxide direnv \
	gh node npm claude opencode treehouse tmux-sessionizer tmux-sessionizer-treehouse tmux-my-todos tmux-my-notes; do
	if command -v "$bin" >/dev/null 2>&1; then
		pass "'$bin' on PATH ($(command -v "$bin"))"
	else
		fail "'$bin' not found on PATH"
	fi
done

# Interactive shells must resolve the user-layer tools on their own, not just
# this script's inherited PATH (agent harnesses snapshot a fresh shell).
for sh in bash zsh; do
	command -v "$sh" >/dev/null 2>&1 || continue
	# shellcheck disable=SC2016  # $b expands in the child shell
	missing="$(env -i HOME="$HOME" USER="$USER" TERM=dumb "$sh" -ic 'for b in tmux-sessionizer treehouse gh-axi lavish-axi; do command -v "$b" >/dev/null || printf "%s " "$b"; done' </dev/null 2>/dev/null)"
	if [ -z "$missing" ]; then
		pass "fresh '$sh -i' resolves tmux-sessionizer, treehouse, axi bins"
	else
		fail "fresh '$sh -i' cannot find: $missing"
	fi
done

# Package placement rule: never both. A tool installed by mise (Omarchy's
# omarchy-tools.toml or the user's) and by home.packages is a duplicate.
mise_installs="${MISE_DATA_DIR:-$HOME/.local/share/mise}/installs"
if [ -d "$mise_installs" ] && [ -d "$HOME/.nix-profile/bin" ]; then
	dupes=""
	for tool in "$mise_installs"/*; do
		name="$(basename "$tool")"
		[ -e "$HOME/.nix-profile/bin/$name" ] && dupes+="$name "
	done
	if [ -z "$dupes" ]; then
		pass "no tool installed by both mise and home.packages"
	else
		warn "installed by both mise and home.packages (drop one): $dupes"
	fi
fi

# ---------------------------------------------------------------------------
section "Pinned npm globals (~/.npm-global, vendored install-axi-family.sh)"

npm_prefix="$HOME/.npm-global"
if command -v npm >/dev/null 2>&1 && command -v jq >/dev/null 2>&1; then
	installed_json="$(npm ls -g --prefix "$npm_prefix" --depth=0 --json 2>/dev/null || true)"
	# Pins are read live from the install script, so a bump never needs an
	# edit here: `installAxiPkg <pkg> <version> <skill>`.
	while read -r _ pkg want skill; do
		have="$(jq -r --arg p "$pkg" '.dependencies[$p].version // ""' <<<"$installed_json")"
		if [ "$have" = "$want" ]; then
			pass "$pkg $have (pinned)"
		elif [ -z "$have" ]; then
			fail "$pkg not installed in $npm_prefix (pin $want) - run ./rebuild.sh"
		else
			fail "$pkg is $have, pin is $want - run ./rebuild.sh"
		fi
		skill_file="$DIR/config/skills/$skill/SKILL.md"
		[ -s "$skill_file" ] || fail "$skill_file missing or empty"
	done < <(grep -E '^installAxiPkg ' "$DIR/vendor/dotfiles/home/skills/install-axi-family.sh")
else
	fail "npm/jq not on PATH, skipping pinned npm checks"
fi

# ---------------------------------------------------------------------------
section "home-manager links (parsed from home.nix)"

# Every `link "<path>"` / `vendored "<path>"` / `${repo}/<path>` entry in
# home.nix's home.file must resolve (through HM's store hop) back into this
# repo, to the same file the repo path itself resolves to. Parsed live from
# home.nix so a new link never needs an edit here.
# Only the `home.file = ... {` block (closed by a two-space `};`), and only
# keys that are $HOME-relative paths, so sessionPath/activation strings
# never parse as links.
link_pairs="$(awk '
	/^  home\.file = / { in_block = 1; next }
	in_block && /^  };/ { in_block = 0 }
	!in_block { next }
	match($0, /^[[:space:]]*"([^"$\/][^"]*)"/, k) { key = k[1] }
	key == "" { next }
	match($0, /\$\{repo\}\/([^"]+)"/, r) { print key "\t" r[1]; key = ""; next }
	match($0, /(^|[^[:alnum:]])link "([^"]+)"/, l) { print key "\tconfig/" l[2]; key = ""; next }
	match($0, /(^|[^[:alnum:]])vendored "([^"]+)"/, v) { print key "\tvendor/dotfiles/home/" v[2]; key = "" }
' "$DIR/home.nix")"
if [ -z "$link_pairs" ]; then
	fail "parsed no home.file links from home.nix - parser out of date?"
fi
while IFS=$'\t' read -r rel target; do
	[ -n "$rel" ] || continue
	path="$HOME/$rel"
	expected="$(readlink -f "$DIR/$target")"
	if [ ! -L "$path" ]; then
		if [ ! -e "$path" ]; then
			fail "~/$rel missing - run ./rebuild.sh"
		elif cmp -s "$path" "$DIR/$target"; then
			# home-manager's link step skips a plain file that is byte-identical
			# to the new source, even with force = true - so it stays a copy
			# until the repo file changes. Harmless now; live edits just won't
			# reach it until the next rebuild after a change.
			warn "~/$rel is a plain copy identical to $target (HM skips identical files) - 'rm' it and rebuild to link it now"
		else
			fail "~/$rel exists but is not an HM link (and differs from $target)"
		fi
		continue
	fi
	actual="$(readlink -f "$path")"
	if [ "$actual" = "$expected" ]; then
		pass "~/$rel -> $target"
	else
		fail "~/$rel -> $actual (expected $expected)"
	fi
done <<<"$link_pairs"

# Submodules (config/nvim = the kickstart.nvim fork, linked above): must be
# initialized and at the commit this repo pins; local edits only warn.
while read -r status_line; do
	[ -n "$status_line" ] || continue
	flag="${status_line:0:1}"; sub_path="$(awk '{print $2}' <<<"${status_line:1}")"
	# update = none: a gitlink deliberately never checked out here (the
	# vendored dotfiles tree's own nvim pointer - config/nvim is the real one).
	[ "$(git -C "$DIR" config -f .gitmodules --get "submodule.$sub_path.update" 2>/dev/null)" = none ] && continue
	case "$flag" in
		-) fail "submodule $sub_path not initialized - git submodule update --init" ;;
		+) warn "submodule $sub_path checked out at a different commit than pinned - commit the pointer or 'git submodule update'" ;;
		U) fail "submodule $sub_path has merge conflicts" ;;
		*) pass "submodule $sub_path at pinned commit" ;;
	esac
	if [ "$flag" != "-" ] && [ -n "$(git -C "$DIR/$sub_path" status --porcelain 2>/dev/null)" ]; then
		warn "submodule $sub_path has uncommitted changes - commit them in the fork"
	fi
done < <(git -C "$DIR" submodule status 2>/dev/null)

hm_gens="$(find "$HOME/.local/state/nix/profiles" -maxdepth 1 -name 'home-manager-*-link' 2>/dev/null | wc -l)"
if [ "$hm_gens" -gt 10 ]; then
	warn "$hm_gens home-manager generations kept - run ./prune.sh"
else
	pass "$hm_gens home-manager generations kept"
fi

lock_age_days="$(( ( $(date +%s) - $(jq -r '.nodes.nixpkgs.locked.lastModified' "$DIR/flake.lock") ) / 86400 ))"
if [ "$lock_age_days" -gt 60 ]; then
	warn "flake.lock nixpkgs is $lock_age_days days old - consider 'nix flake update'"
else
	pass "flake.lock nixpkgs is $lock_age_days days old"
fi

# ---------------------------------------------------------------------------
section "User services (home.nix systemd.user)"

for unit in ac-stay-awake.service waynergy.service opencode-usage.timer; do
	state="$(systemctl --user is-active "$unit" 2>/dev/null)"
	if [ "$state" = "active" ]; then
		pass "$unit active"
	else
		fail "$unit is '${state:-unknown}' - journalctl --user -u $unit"
	fi
done

# ---------------------------------------------------------------------------
section "Hyprland overrides"

if timeout 5 hyprctl instances >/dev/null 2>&1; then
	errors="$(hyprctl configerrors 2>&1)"
	if [ -z "$(tr -d '[:space:]' <<<"$errors")" ]; then
		pass "hyprctl configerrors is empty"
	else
		fail "Hyprland config errors: $errors"
	fi
else
	warn "no live Hyprland instance reachable, skipping configerrors"
fi

# ---------------------------------------------------------------------------
section "System layer (build/omarchy-setup.sh deploys)"

# Same src -> dest pairs omarchy-setup.sh installs (cmp-gated there too).
# A FAIL here means the repo changed since the last system deploy.
system_files=(
	"config/modprobe.d/apple-keyboard-spi.conf:/etc/modprobe.d/apple-keyboard-spi.conf"
	"config/modprobe.d/blacklist-lpss-dma.conf:/etc/modprobe.d/blacklist-lpss-dma.conf"
	"config/modprobe.d/kbd-backlight.conf:/etc/modprobe.d/kbd-backlight.conf"
	"config/modprobe.d/backlight-screen.conf:/etc/modprobe.d/backlight-screen.conf"
	"config/udev/rules.d/60-spi-pio.rules:/etc/udev/rules.d/60-spi-pio.rules"
	"config/logind/30-lid-toggle.conf:/etc/systemd/logind.conf.d/30-lid-toggle.conf"
	"config/systemd/system-sleep/zz-suspend-debug:/usr/lib/systemd/system-sleep/zz-suspend-debug"
	"config/libinput/local-overrides.quirks:/etc/libinput/local-overrides.quirks"
	"config/actkbd/actkbd.conf:/etc/actkbd.conf"
	"config/actkbd/actkbd.service:/etc/systemd/system/actkbd.service"
	"config/actkbd/kbd-backlight-step:/usr/local/bin/kbd-backlight-step"
)
for pair in "${system_files[@]}"; do
	src="$DIR/${pair%%:*}"; dest="${pair##*:}"
	if [ ! -e "$dest" ]; then
		fail "$dest missing - run ./build/omarchy-setup.sh"
	elif cmp -s "$src" "$dest"; then
		pass "$dest matches repo"
	else
		fail "$dest differs from ${pair%%:*} - run ./build/omarchy-setup.sh"
	fi
done
check "/etc/mkinitcpio.conf.d/apple-spi-keyboard.conf present" \
	"/etc/mkinitcpio.conf.d/apple-spi-keyboard.conf missing - run ./build/omarchy-setup.sh" \
	test -e /etc/mkinitcpio.conf.d/apple-spi-keyboard.conf

# The brcmfmac auto-reload hook was deliberately removed (AGENTS.md "Suspend
# debugging"); it must not come back by accident.
if [ -e /usr/lib/systemd/system-sleep/brcmfmac-reload ]; then
	fail "brcmfmac-reload system-sleep hook is installed again - see maint/disable-suspend-hooks.sh"
else
	pass "brcmfmac-reload hook absent (suspend is stock)"
fi

state="$(systemctl is-enabled actkbd.service 2>/dev/null)"
check "actkbd.service enabled" "actkbd.service is '${state:-unknown}'" test "$state" = enabled

ignore_line="$(grep -E '^IgnorePkg' /etc/pacman.conf 2>/dev/null)"
for pkg in linux linux-headers linux-docs linux-omarchy linux-omarchy-headers; do
	if grep -qE "(=|[[:space:]])${pkg}([[:space:]]|$)" <<<"$ignore_line"; then
		pass "IgnorePkg holds $pkg"
	else
		fail "IgnorePkg missing $pkg - 'omarchy update' could replace the patched kernel"
	fi
done
hook="$HOME/.config/omarchy/hooks/pre-refresh-pacman.d/keep-ignorepkg"
check "keep-ignorepkg refresh hook installed" "$hook missing or not executable" test -x "$hook"

# ---------------------------------------------------------------------------
section "Patched kernel + keyboard"

kernel="$(uname -r)"
# Local builds bump pkgrel to N.M (e.g. 7.2.15-2.1-omarchy); stock is N.
if [[ $kernel =~ -[0-9]+\.[0-9]+(-|$) ]]; then
	pass "running locally patched kernel $kernel"
else
	fail "running $kernel - not a local (N.M pkgrel) build; SPI keyboard patches absent"
fi
if lsmod | grep -q '^applespi'; then
	pass "applespi loaded"
else
	fail "applespi not loaded - internal keyboard/trackpad dead"
fi
if dmesg_out="$(journalctl -k -b 2>/dev/null)" && [ -n "$dmesg_out" ]; then
	if grep -qi 'disabling DMA' <<<"$dmesg_out"; then
		pass "SPI DMA quirk fired this boot"
	else
		fail "SPI DMA quirk did not fire this boot (journalctl -k -b | grep -i 'disabling DMA')"
	fi
else
	warn "kernel journal unreadable as this user, skipping DMA-quirk check"
fi

# ---------------------------------------------------------------------------
section "tmux"

tmux_conf="$DIR/config/tmux/tmux.conf"
# The base config and the sessionizer family are symlinks into the vendored
# dotfiles tree; every one must resolve.
for f in "$DIR/config/tmux/tmux.base.conf" "$DIR"/config/tmux/tmux-scripts/* "$DIR"/config/tmux/tmux-scripts/.default-tmux-sessionizer-config; do
	if [ -L "$f" ] && [ ! -e "$f" ]; then
		fail "${f#"$DIR"/} is a dangling symlink - vendored file moved? check vendor/dotfiles"
	fi
done
pass "tmux base + sessionizer symlinks resolve into vendor/dotfiles"
sock="$scratch/tmux.sock" # inside scratch: removed with it on exit
# Start bare, then source-file: a detached start with -f swallows config
# errors (parsing just stops at the bad line), source-file reports them.
if tmux -S "$sock" -f /dev/null new-session -d -s smoke 2>"$scratch/tmux-err"; then
	if tmux -S "$sock" source-file "$tmux_conf" >"$scratch/tmux-err" 2>&1 && [ ! -s "$scratch/tmux-err" ]; then
		pass "tmux config loads cleanly on a throwaway server"
	else
		fail "tmux config has errors: $(tr '\n' ' ' <"$scratch/tmux-err")"
	fi
	keys="$(tmux -S "$sock" list-keys -T prefix 2>/dev/null)"
	for k in f t T W; do
		if grep -qE "prefix +$k +" <<<"$keys"; then
			pass "prefix $k bound"
		else
			fail "prefix $k not bound in the prefix table"
		fi
	done
	if tmux -S "$sock" show-hooks -g 2>/dev/null | grep -q 'tmux-sessionizer-treehouse-cleanup'; then
		pass "session-closed hook releases treehouse leases"
	else
		fail "session-closed treehouse cleanup hook missing"
	fi
	tmux -S "$sock" kill-server 2>/dev/null || true
else
	fail "tmux failed to start with $tmux_conf: $(cat "$scratch/tmux-err")"
fi

# Sessionizer hand-off (regression from dotfiles: "open terminal failed: not
# a terminal" when attach ran from a keybinding with no TTY). Both scripts
# must pick attach vs switch from client presence, not $TMUX alone.
for s in tmux-sessionizer tmux-sessionizer-treehouse; do
	if grep -q 'list-clients' "$DIR/config/tmux/tmux-scripts/$s"; then
		pass "$s gates attach on client presence (list-clients)"
	else
		fail "$s does not consult 'tmux list-clients' - may attach without a TTY"
	fi
done

# Sessionizer layout (ported from dotfiles' verify.sh): lay a fixture config
# out with the real lib on a throwaway server whose panes run `cat` (typed
# commands are echoed, never run) and compare windows, '# pane:' splits,
# sizes, dirs and titles with the expected layout.
lib="$DIR/config/tmux/tmux-scripts/tmux-sessionizer-lib.sh"
mkdir -p "$scratch/project/sub"
printf '%s\n' '# name: one' 'echo a' '---' '# name: two' '# pane: title=main' 'echo b' \
	'# pane: right 25% dir=sub title=side' 'echo c' '# pane: below' 'echo d' \
	>"$scratch/project/.tmux-sessionizer-config"
printf '%s\n' 'set -g default-command cat' 'set -g base-index 1' >"$scratch/tmux.conf"
layout="$(
	export TMUX_TMPDIR="$scratch"
	unset TMUX
	tmux -f "$scratch/tmux.conf" new-session -d -s layout -c "$scratch/project" -x 200 -y 50 || exit 1
	# shellcheck disable=SC1090
	source "$lib"
	apply_session_config layout "$scratch/project" >/dev/null 2>&1
	tmux list-windows -t layout -F 'window #{window_index} #{window_name} panes=#{window_panes}'
	tmux list-panes -t layout:2 -F 'pane #{pane_width} #{b:pane_current_path} title=#{pane_title} active=#{pane_active}'
	tmux kill-server
)"
expected_layout="window 1 one panes=1
window 2 two panes=3
pane 149 project title=main active=1
pane 50 sub title=side active=0
pane 50 project title= active=0"
if [ "$layout" = "$expected_layout" ]; then
	pass "sessionizer lays out windows, right/below splits, sizes, dirs and titles"
else
	fail "sessionizer layout differs - got: $(tr '\n' ';' <<<"$layout")"
fi

# ---------------------------------------------------------------------------
section "zsh (login shell: shared dotfiles zshrc + config/zsh/)"

if ! command -v zsh >/dev/null 2>&1; then
	warn "zsh not installed - see the build/omarchy-setup.sh prerequisites"
else
	custom="${XDG_DATA_HOME:-$HOME/.local/share}/oh-my-zsh-custom"
	for d in themes/powerlevel10k plugins/zsh-autosuggestions plugins/zsh-syntax-highlighting; do
		if [ -e "$custom/$d" ]; then
			pass "\$ZSH_CUSTOM/$d -> $(readlink -f "$custom/$d")"
		else
			fail "\$ZSH_CUSTOM/$d missing or dangling - install its package (build/omarchy-setup.sh), then ./rebuild.sh"
		fi
	done
	check "oh-my-zsh installed (/usr/share/oh-my-zsh)" "oh-my-zsh missing - yay -S oh-my-zsh-git" \
		test -r /usr/share/oh-my-zsh/oh-my-zsh.sh

	# A real interactive startup: clean env, under a pty (zle needs one), as
	# a new terminal would start it. Anything printed besides the probe
	# lines is startup noise or an error.
	cat >"$scratch/probe.zsh" <<'PROBE'
print -r -- "@@ p10k=$+functions[p10k] ga=$+functions[ga] zd=$+functions[zd] tdl=$+functions[tdl] opencode=$(whence -w opencode)"
missing=(); for b in tmux-sessionizer treehouse gh-axi nvim mise zoxide eza claude opencode node direnv; do (( $+commands[$b] )) || missing+=$b; done
print -r -- "@@ missing=${missing[*]}"
PROBE
	out="$(cd "$HOME" && env -i HOME="$HOME" USER="$USER" TERM=xterm-256color LANG="${LANG:-C.UTF-8}" PATH=/usr/local/bin:/usr/bin:/bin \
		script -qec "zsh -i -c 'source $scratch/probe.zsh'" /dev/null 2>&1 | tr -d '\r')"
	noise="$(grep -v '^@@ ' <<<"$out" | grep -v '^[[:space:]]*$')"
	if [ -z "$noise" ]; then
		pass "interactive zsh starts with no errors or stray output"
	else
		fail "interactive zsh startup printed: $(head -5 <<<"$noise" | tr '\n' ' ')"
	fi
	if grep -q '^@@ p10k=1 ga=1 zd=1 tdl=1 opencode=opencode: function' <<<"$out"; then
		pass "zsh loads Powerlevel10k, Omarchy's aliases/functions and the opencode wrapper"
	else
		fail "zsh is missing pieces: $(grep '^@@ p10k' <<<"$out")"
	fi
	missing="$(sed -n 's/^@@ missing=//p' <<<"$out")"
	if [ -z "$missing" ]; then
		pass "zsh resolves sessionizer, treehouse, axi, mise and node tools"
	else
		fail "zsh cannot find: $missing"
	fi

	login_shell="$(getent passwd "$USER" | cut -d: -f7)"
	if [ "${login_shell##*/}" = zsh ]; then
		pass "login shell is zsh ($login_shell)"
	else
		warn "login shell is $login_shell - once the checks above pass: chsh -s /usr/bin/zsh"
	fi
fi

# ---------------------------------------------------------------------------
section "Secrets (presence only - contents are never read)"

check ".env.vault present" ".env.vault missing" test -f "$DIR/.env.vault"
if [ -f "$DIR/.env" ]; then
	pass ".env present (opencode MCP secrets)"
else
	warn ".env missing - run build/decrypt-secrets.sh before launching opencode"
fi
check "~/.ssh/github key present" "~/.ssh/github key missing" test -f "$HOME/.ssh/github"

# ---------------------------------------------------------------------------
section "Repo scripts (shellcheck)"

if command -v shellcheck >/dev/null 2>&1; then
	mapfile -t scripts < <(
		cd "$DIR" && git ls-files | while read -r f; do
			# Vendored dotfiles (and symlinks into it) are linted upstream.
			[ -f "$f" ] && [ ! -L "$f" ] || continue
			[[ $f == vendor/* ]] && continue
			# Shebang scripts, plus sourced-only files marked with a
			# `# shellcheck shell=bash` directive on their first line.
			head -1 "$f" | grep -qE '^#!.*\b(ba)?sh\b|^# shellcheck shell=' && printf '%s\n' "$f"
		done
	)
	if (cd "$DIR" && shellcheck -S warning "${scripts[@]}" >"$scratch/sc" 2>&1); then
		pass "shellcheck clean on ${#scripts[@]} scripts"
	else
		fail "shellcheck findings in: $(grep -oE '^In [^ ]+' "$scratch/sc" | sort -u | cut -c4- | tr '\n' ' ')"
	fi
else
	warn "shellcheck not installed - 'omarchy pkg add shellcheck actionlint'"
fi

# ---------------------------------------------------------------------------
printf "\n${grn}%d passed${end}, ${yel}%d warned${end}, ${red}%d failed${end}\n" "$pass_count" "$warn_count" "$fail_count"
if [ "$fail_count" -gt 0 ]; then
	printf '%s\n' "${red}Environment looks broken - keep the old terminal open.${end}"
	exit 1
fi
printf '%s\n' "${grn}Environment looks good.${end}"
