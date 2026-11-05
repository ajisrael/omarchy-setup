#!/usr/bin/env bash
# Pins and installs the axi-family CLIs (kunchenguid's agent-ergonomic
# GitHub/browser/HTML-review wrappers) to exact, reviewed npm versions,
# instead of relying on their documented unpinned `npx -y <pkg>` skill
# invocation - a supply-chain exposure.
#
# Run via home.nix's installAxi activation block, which sets
# NPM_CONFIG_PREFIX before calling this, and in turn calls
# sync-axi-skill.sh to regenerate each SKILL.md (Nix's nodejs defaults npm's
# global-install prefix to its own read-only /nix/store path, so this
# script never overrides the prefix itself - it just inherits it).
#
# Also regenerates each package's local SKILL.md via sync-axi-skill.sh on
# every run (not only when the version changes), so bumping a version here
# and running ./rebuild.sh updates both the binary and its matching skill
# together with no manual re-copy/re-diff. Add more installAxiPkg lines below
# as new axi family packages are adopted.
#
# gh-axi, lavish-axi, tasks-axi and quota-axi are the firstmate fleet's
# blocking dependencies: firstmate's bin/fm-bootstrap.sh refuses to dispatch
# work without them and treats an installed version below its floor as
# MISSING. Keep these pins at or above the floors owned there (gh-axi 0.1.29,
# lavish-axi 0.1.77 for boards / 0.1.80 for synchronous reply acceptance,
# tasks-axi 0.2.6); the floors track the current latest release of each tool
# and are expected to drift upward.
#
# chrome-devtools-axi must stay >= 0.1.31: chrome-devtools-mcp 1.8+ requires
# pageId on page-scoped tools, and the pageId-injection fix landed there
# (upstream 6a9709e). 0.1.26 and older fail every page-scoped call with
# `MCP error -32602 ... Required at pageId`.
#
# Usage: install-axi.sh <npm-bin> <jq-bin> <skills-dir>
set -euo pipefail

npm_bin="$1"
jq_bin="$2"
skills_dir="$3"
sync_script="$(dirname "${BASH_SOURCE[0]}")/sync-axi-skill.sh"

installAxiPkg() {
  local pkg="$1" version="$2" skillName="$3"
  local installed
  # npm ls -g exits non-zero when the package isn't installed yet (or the
  # prefix dir doesn't exist yet on a fresh machine) - under this script's
  # `set -e -o pipefail`, that would otherwise kill the whole activation
  # silently before ever reaching the install step below.
  installed="$( ("$npm_bin" ls -g --depth=0 --json "$pkg" 2>/dev/null || true) \
    | "$jq_bin" -r --arg pkg "$pkg" '.dependencies[$pkg].version // ""')"
  if [ "$installed" != "$version" ]; then
    "$npm_bin" install -g "$pkg@$version"
  fi
  bash "$sync_script" "$npm_bin" "$pkg" "$skillName" "${skills_dir}/${skillName}"
}

installAxiPkg gh-axi 0.1.35 gh-axi
installAxiPkg chrome-devtools-axi 0.1.34 chrome-devtools-axi
installAxiPkg lavish-axi 0.1.82 lavish
installAxiPkg tasks-axi 0.2.6 tasks-axi
installAxiPkg quota-axi 0.1.57 quota-axi
