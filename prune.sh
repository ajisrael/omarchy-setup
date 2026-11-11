#!/usr/bin/env bash
# Reclaim disk from the user layer: old home-manager and nix-profile
# generations (keeping the last KEEP), the store paths only those generations
# kept alive, and mise tool versions nothing requires any more.
#
# Deleting a generation only drops a GC root - the space comes back when the
# garbage collector runs, so both happen here together. mise's own prune
# keeps every version a tracked config still pins or a process still runs.
#
# Runs as the normal user: standalone home-manager and the per-user nix
# profile live under ~/.local/state/nix/profiles, and the nix daemon lets any
# user collect garbage (it only ever deletes unreachable paths). There is no
# system profile on this box - the system layer is pacman.
#
# Shows the plan first and asks before deleting anything.
#
# Usage: ./prune.sh [--keep N] [--dry-run] [--yes]
#   --keep N    generations to keep per profile (default 10; verify.sh warns
#               above 10)
#   --dry-run   show the plan only
#   --yes       skip the confirmation prompt
set -euo pipefail

KEEP=10
DRY_RUN=0
ASSUME_YES=0
while [ $# -gt 0 ]; do
	case "$1" in
		--keep) KEEP="${2:?--keep needs a number}"; shift 2 ;;
		--dry-run) DRY_RUN=1; shift ;;
		--yes) ASSUME_YES=1; shift ;;
		-h|--help) sed -n '2,/^set -euo/{/^set -euo/d;s/^# \{0,1\}//;p}' "$0"; exit 0 ;;
		*) echo "prune.sh: unknown argument '$1' (see --help)" >&2; exit 2 ;;
	esac
done
[[ $KEEP =~ ^[1-9][0-9]*$ ]] || { echo "prune.sh: --keep must be a positive integer" >&2; exit 2; }

if [ "$(id -u)" -eq 0 ]; then
	echo "prune.sh: run as your normal user, not root - the profiles are per-user" >&2
	exit 1
fi

profiles_dir="${XDG_STATE_HOME:-$HOME/.local/state}/nix/profiles"
profiles=()
for name in home-manager profile; do
	[ -e "$profiles_dir/$name" ] && profiles+=("$profiles_dir/$name")
done

echo "==> Plan (keeping the last $KEEP generations per profile)"
for p in "${profiles[@]}"; do
	echo "--- $(basename "$p")"
	plan="$(nix-env --profile "$p" --delete-generations "+$KEEP" --dry-run 2>&1)"
	echo "${plan:-    nothing to remove}"
done
echo "--- nix store"
echo "    $(nix-store --gc --print-dead 2>/dev/null | wc -l) paths already unreachable (more once the generations above go)"
if command -v mise >/dev/null 2>&1; then
	echo "--- mise"
	mise prune --dry-run 2>&1 | grep -E 'is prunable|is kept' | sed 's/^mise /    /' || echo "    nothing to prune"
fi

if [ "$DRY_RUN" -eq 1 ]; then
	echo "Dry run - nothing changed."
	exit 0
fi

if [ "$ASSUME_YES" -ne 1 ]; then
	if [ ! -t 0 ]; then
		echo "prune.sh: no terminal to confirm on - rerun with --yes to proceed" >&2
		exit 1
	fi
	read -r -p "Proceed? [y/N] " answer
	[[ $answer =~ ^[Yy]$ ]] || { echo "Aborted - nothing changed."; exit 0; }
fi

for p in "${profiles[@]}"; do
	echo "==> Pruning $(basename "$p") generations"
	nix-env --profile "$p" --delete-generations "+$KEEP"
done

echo "==> Collecting garbage"
before="$(df --output=avail -B1M /nix/store | tail -1)"
nix-store --gc
after="$(df --output=avail -B1M /nix/store | tail -1)"

if command -v mise >/dev/null 2>&1; then
	echo "==> Pruning unused mise tool versions"
	mise prune --yes
fi

echo "Done. Nix store GC freed ~$(( after - before )) MiB."
