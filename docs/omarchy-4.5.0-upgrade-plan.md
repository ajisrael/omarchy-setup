# Omarchy 4.5.0 Upgrade Plan - Bespoke Kernel + Patch Stack Port

**Executed 2026-11-05**: Omarchy 4.5.0-3 running on patched `linux-omarchy`
7.2.15-2.1 (quirk verified in dmesg, stock `linux` kept as the Limine
fallback). Phase 5 (IgnorePkg/hook) landed the same day. Kept as the record
and template for the next Omarchy version bump.

Status: **in progress**. Rewritten 2026-11-05 against Omarchy 4.0.0-1
(installed) and v4.5.0 (latest stable on `pkgs.omarchy.org/stable`).
Supersedes the 2026-09-17 4.0.4 version of this document.

Chosen direction: **Option A - embrace the Omarchy kernel and port the
MacBookPro12,1 SPI patch stack onto it.** Rejected: keep booting the patched
stock `linux` (fights future migrations over BOOT_ORDER and drifts from the
kernel Omarchy tests against), and stay on 4.0.0 (no upside).

Companion docs: [macbookpro12-1-keyboard-kernel-patch.md](macbookpro12-1-keyboard-kernel-patch.md)
(current patch loop), [macbookpro12-1-keyboard-spi-fix.md](macbookpro12-1-keyboard-spi-fix.md),
[macbookpro12-1-keyboard-s3-resume.md](macbookpro12-1-keyboard-s3-resume.md).

## Situation at time of writing

| | |
|---|---|
| Omarchy installed | 4.0.0-1 |
| Latest stable | v4.5.0 (`omarchy 4.5.0-3`) |
| Kernel installed | `linux 7.1.10.arch1-1.1` - locally patched, `IgnorePkg = linux linux-headers linux-docs` |
| Kernel incoming | `linux-omarchy 7.2.15-1` |
| Bootloader | Limine; `/etc/default/limine` has the LUKS `cryptdevice` cmdline |
| pacman DB age | last synced 2026-08-21; `omarchy update` refreshes it |

## Verified findings (2026-11-05)

- **Upstream 7.2.15 still needs the patch.** `drivers/spi/spi-pxa2xx-pci.c`
  at `v7.2.15` still has `c->enable_dma = 1` with no DMI quirk. Omarchy's
  `config.x86_64` sets `CONFIG_DW_DMAC_PCI=y`, so the module-blacklist
  workaround still cannot remove the DMA device.
- **Both local patches apply cleanly to 7.2.15** with `patch -p1 --fuzz=0`.
  0001 only drifts by line offsets; 0002's suspend/resume context matches
  exactly. No rebase needed for this bump.
- **The kernel migration is unchanged in spirit** (`1789325478`): installs
  `linux-omarchy` + headers (skipped only for T2 Macs), rewrites `BOOT_ORDER`
  to `linux-omarchy, linux-omarchy-*, *, *fallback, Snapshots`, preserves the
  LUKS cmdline, leaves the old kernel installed, and sets reboot-required.
- **New: the PKGBUILD builds `linux-omarchy-nvidia-open` too.** Install only
  `linux-omarchy` and `linux-omarchy-headers`; the NVIDIA package is useless
  on this Mac.
- **Signing keys are the same three** (`validpgpkeys`: Linus, Greg KH,
  Krzysztof Wilczynski); the patch `.sig` files are signed by the last.
- **The `keep-ignorepkg` hook lives at**
  `~/.config/omarchy/hooks/pre-refresh-pacman.d/keep-ignorepkg`, not in
  `/etc/pacman.d/hooks/`. It currently re-adds only the stock kernel trio.
- **The update reorders `/etc/pacman.conf`** (omarchy repo first, migration
  `1791403252`) but preserves the `[options]` section, so `IgnorePkg` for the
  stock kernel survives.

### Migration risk: home-manager symlinks

A 4.0.0 -> 4.5.0 jump runs ~50 migrations. The HM links are
`mkOutOfStoreSymlink` targets that resolve through the nix store to the
**writable repo files**, so migrations can write into the repo:

- `1784401744` uses `sed -i` on `~/.config/tmux/tmux.conf`; this may replace
  the HM symlink with a regular file.
- `1781587663` appends to `tmux.conf` and writes into `~/.config/nvim/`
  (HM-linked to the repo).
- `1781485962` touches `hypr/input.lua` and `bindings.lua`, but it is
  SHA-guarded; our custom files do not match the stock hashes, so it leaves
  them alone.

Mitigation: after the update, inspect `git -C ~/omarchy-setup status`, then
run `./rebuild.sh` to reassert every HM link (`force = true` clobbers any
regular file a migration left behind). Nothing here can corrupt the nix store.

## Execution plan

Do this in one sitting; AC power, heavy apps closed (the kernel build needs
RAM), and a USB keyboard nearby as cheap insurance. Expect 1-2h for the build
on this 4-core i5.

### Phase 0: Pre-flight

1. Record the state:
   `omarchy version`; `uname -r`;
   `pacman -Q linux linux-headers linux-docs`;
   `grep -n IgnorePkg /etc/pacman.conf`; `cat /etc/default/limine`.
2. Snapshot: `omarchy-snapshot create` (the update also takes one, but an
   explicit pre-update snapshot costs nothing).
3. Confirm the running kernel is the patched one: `uname -r` ends in `.1`.

### Phase 1: Repo prep (done in the repo)

New `build/rebuild-omarchy-patch.sh` mirrors the stock loop but clones
`omacom-io/omarchy-pkgs`, inserts both patches into `source=()`, bumps
`pkgrel` (`2` -> `2.1`), imports keys, drops the `linux-omarchy-nvidia-open`
split package (no NVIDIA GPU, and its `nvidia-utils` dependency would
otherwise be pulled in by `makepkg -s`), and installs only `linux-omarchy` +
`linux-omarchy-headers`. `build/setup-patch.sh --omarchy` stages it into
`~/build/linux-omarchy/`.

### Phase 2: The update

1. Run `omarchy update` (never raw `pacman -Syu`; the ALPM guard blocks it).
   It upgrades to 4.5.0-3, runs the migrations, installs unpatched
   `linux-omarchy` 7.2.15-1, and rewrites `BOOT_ORDER`. **Do not reboot.**
2. Verify:
   - `pacman -Q omarchy linux-omarchy linux-omarchy-headers`
   - `grep BOOT_ORDER /etc/default/limine`
   - the LUKS `cryptdevice` line is intact
   - `git -C ~/omarchy-setup status` (migration writes through HM links)
3. If a migration failed, read `/tmp/omarchy-update.log`, fix the cause, and
   rerun `omarchy-migrate` before proceeding.

### Phase 3: Port and install the patched kernel

1. `./build/setup-patch.sh --omarchy`
2. `~/build/linux-omarchy/rebuild-omarchy-patch.sh`
3. The script ends with `sudo limine-mkinitcpio linux-omarchy`; confirm with
   `sudo limine-entry-tool --tree` that the kernel entry shows the new
   pkgrel.

Do **not** boot the unpatched kernel to test it. Source inspection already
proved 7.2.15 has no fix, and an unpatched boot only produces a dead internal
keyboard at the LUKS prompt.

### Phase 4: Boot and verify

1. Reboot straight into the patched `linux-omarchy`.
2. Verify:
   - `uname -r` shows the local pkgrel
   - `journalctl -k -b | grep -i 'disabling DMA'` shows the quirk
   - internal keyboard works at LUKS and login; trackpad responds
   - one S3 suspend/resume restores both (validates 0002)
   - `sudo systemctl status ac-stay-awake waynergy`; brightness/actkbd
   - `hyprctl configerrors` clean
3. Review `git -C ~/omarchy-setup status`, then `./rebuild.sh` to repair any
   HM links the migrations disturbed. `rebuild.sh` runs `hyprctl reload`.

### Phase 5: Make it permanent

1. Add `linux-omarchy linux-omarchy-headers` to `IgnorePkg` and extend the
   keep-ignorepkg hook. `build/omarchy-setup.sh` is updated for this; run it
   when ready.
2. Update `AGENTS.md`, `README.md`, and the kernel-patch doc to target
   `linux-omarchy` (version-bump cadence is now Omarchy's).
3. After a couple weeks of daily use: optionally remove the stock kernel stack
   (`pacman -Rns linux linux-headers linux-docs`), drop the legacy IgnorePkg
   entries, and re-check `limine-entry-tool --tree` because the `*, *fallback`
   slots then only match linux-omarchy variants.

## Rollback story

- The Limine menu keeps the stock patched `linux` 7.1.10 entry for as long as
  it is installed; select it if the new kernel misbehaves.
- Unpatched 7.2.15 is never booted in this plan.
- If a patched linux-omarchy build boots but S3 resume regresses, rebase
  `0002` against the newer tree or fall back to the stock kernel that day.
- Catastrophic: the pre-update Snapper snapshot is bootable from the
  `Snapshots` Limine entry.
