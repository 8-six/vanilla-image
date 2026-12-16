## Vib image

This repository is a Vanilla OS image built by Vib 1.1 (`vibversion: 1.1.0`) from `recipe.yml`. `just build` installs
Vib when missing, writes the git-ignored `Containerfile` and builds it with Podman. The recipe uses
`ghcr.io/vanilla-os/gnome-nvidia-modern:latest`, the image of `Vanilla-OS/nvidia-exp-image`, as its `base`. Vib cannot
import a whole recipe, so reuse comes from that base image and from remote modules. Docs:
`https://github.com/Vanilla-OS/vib/tree/main/docs/articles/en`.

Layout, created only when needed:

- `cmd/`: one Go program per directory, with its tests next to it. The `tools` stage of `recipe.yml` vets and tests all
  of them, and builds only those that belong in the image, such as `gorun`, to `/usr/bin/`.
- `modules/`: one module per YAML file, named `NN-purpose.yml`.
- `includes.container/`: a filesystem tree copied to `/` of the image when the stage sets `addincludes: true`.
- `plugins/`: Vib plugins (`apt`, `go`, `meson` and others), git-ignored; `just build` downloads them, shared ones live in
  `/usr/share/vib/plugins/`.

Recipe rules:

- Every module has a unique `name` and a `type`: `apt`, `shell`, `includes`, `flatpak`, `go`, `make`, `meson`, `cmake`,
  `dpkg-buildpackage`, `cargo-deb` or a plugin name. A module `name` is also its `/sources/NAME` directory.
- Modules run in the listed order. A module list goes through `includes`, one file per entry, never a directory. Remote
  entries use `gh:org/repo:branch:path` or a URL; pin a branch or tag, because the default branch of
  `Vanilla-OS/nvidia-exp-image` is `dev`.
- Every `file` and `tar` source has a SHA-256 `checksum`; a `git` source has one of `branch`, `tag` or `commit`;
  `only-arches` limits a source to `amd64` or `arm64`. Support both architectures.
- Packages come from `apt` modules. Image-level changes use `apt-get` between `lpkg --unlock` and `lpkg --lock`, because
  Vanilla OS locks the package manager; `abroot` also reads `iPkgMng*` from `usr/share/abroot/abroot.json`.
- `cleanup` removes caches at the stage or module level; a module that downloads or builds cleans up after itself.
- Shell steps run non-interactively as root: `DEBIAN_FRONTEND=noninteractive` is set in `args`.

Desktop: Umbriel replaces GNOME. Docs: `https://docs.noctalia.dev/umbriel/`.

- Debian packages come from the NickH APT repository `https://pkg.noctalia.dev/deb/`, suite `unstable/` because the base
  is Debian sid. The keyring `.deb` has a SHA-256 `checksum`; the `.sources` file lives in `includes.container`.
- The installed set is `umbriel`, `xdg-desktop-portal-umbriel`, `noctalia` (shell and launcher), `noctalia-greeter`
  (greetd greeter) and `kitty` (terminal of the default keybinds). Noctalia needs `libjxl0.13`, so `00-apt-snapshot.yml`
  moves `/etc/apt/sources.list.d/vanilla-base.sources` to a newer `repo3.vanillaos.org` snapshot. Drop that module once
  `gnome-nvidia-modern` is built on a snapshot that has `libjxl0.13`.
- Install the new packages first, then purge GNOME (`gdm3`, `gnome-shell*`, `gnome-session`, `mutter`,
  `gnome-control-center`, `xdg-desktop-portal-gnome`); the reverse order makes apt pull in Cinnamon. `ptyxis` is purged too,
  so `20-packages.yml` lists `xdg-terminal-exec` and a schema override points the Nautilus terminal entry to `kitty`.
- Portals: the session sets `XDG_CURRENT_DESKTOP=Umbriel`, so `umbriel-portals.conf` applies. The copy in
  `includes.container/etc/xdg-desktop-portal/` overrides the packaged one and adds the `Secret` backend. Keep
  `xdg-desktop-portal-gtk` as the fallback and never reinstall `xdg-desktop-portal-gnome`.
- Display manager: `greetd` with `noctalia-greeter` (`systemctl enable greetd.service`); GDM and
  `fix-gdm-permissions.service` stay disabled. The session entry `umbriel.desktop` starts `start-umbriel`.
- User config: `/etc/xdg/umbriel/config.toml` includes the packaged `/usr/share/umbriel/config.toml` and sets
  the keyboard layout, input method variables and Noctalia keybinds; the packaged file already holds the Noctalia window and layer rules. Check it with
  `umbriel config validate`.
- Input: `fcitx5` replaces `ibus`. Umbriel sets the `us` layout with the `intl` variant. `XCOMPOSEFILE` points to
  `/etc/xdg/umbriel/XCompose`, which turns dead acute + `c` into `ç`. The user unit `/etc/systemd/user/fcitx5.service` (`Restart=always`) runs it; Umbriel sets `XMODIFIERS` and
  `QT_IM_MODULE`; never set `GTK_IM_MODULE`, because GTK uses the Wayland text-input protocol.
- `/etc/xdg/noctalia/config.toml` sets `shell.polkit_agent = true`. GNOME Shell was the polkit agent; without one, every
  password prompt fails, such as the 1Password unlock and SSH requests. It also enables the `lock` and `screen-off` idle
  behaviors, which Noctalia ships disabled.
- `/etc/xdg/qt6ct/qt6ct.conf` selects the colors that Noctalia generates. `qt6ct` copies it for users without a config.
- `greetd` PAM calls `pam_gnome_keyring` so the login keyring unlocks for Noctalia's Secret Service storage.
- Noctalia runs as the user unit `/etc/systemd/user/noctalia.service` (`Restart=always`), enabled globally for
  `umbriel-session.target`. Do not put `noctalia` or `fcitx5` in `general.autostart`; two instances would run.
- `shell.launch_apps_as_systemd_services` stays `true`. Without it, apps from the launcher run inside `noctalia.service`, and
  a crash of Noctalia closes all of them.
- TOML under `includes.container` is ordered: tables first, `[keybinds]` last, groups separated by a blank line, and
  groups and keys sorted a-z, except `window_rule` entries whose later rule overrides an earlier one (the Steam rules). Keybind groups are 1Password, Column, Column to monitor, Column to workspace, Focus, Media, Monitor focus, Noctalia, Overview, Resize, Scratchpad, Window and
  Workspace.
- Modules are numbered by group: `0x` apt base, `1x` repositories, `2x` packages, `3x` removals, `4x` services, `5x`
  theming. Leave gaps for new modules.
- First setup: the installer creates the user `vanilla` in the group `vanilla-first-setup`. The `greetd` drop-in
  `zz-firstsetup.conf` runs `firstsetup-greetd-config` before greetd starts; it adds an `[initial_session]` for the first
  member of that group. `firstsetup-session` masks `umbriel-session.target` for that session, because Umbriel always starts
  it and it pulls in Noctalia and a second `vanilla-first-setup`. `firstsetup-client` runs the wizard and then quits Umbriel.
- The wizard session sets no keyboard layout, so it uses the system layout from the installer, as the greeter does.
- `umbriel config set` takes TOML values: quote strings, as in `umbriel config set input.keyboard.layout '"br"'`.
- The scripts in `includes.container/usr/share/org.vanillaos.FirstSetup/` replace packaged ones that call GNOME.
- `bluetooth.service.d/10-no-adapter.conf` lets `bluetoothd` run without an adapter. Without it, Noctalia waits 25 seconds
  for `org.bluez` at login on machines that have no Bluetooth.

Memory, games and network:

- `/etc/default/zramswap` makes the zram swap as large as the RAM, with `zstd`; `sysctl.d/70-zram.conf` tunes swapping for
  it.
- `30-remove-gnome.yml` marks `systemd-oomd` as manual, because `autoremove` drops it with GNOME. Do not install it after
  `00-apt-snapshot.yml`: the newer snapshot upgrades systemd to a release candidate.
- `modules-load.d/ntsync.conf` loads `ntsync` for Wine and Proton.
- `udev/rules.d/61-writeback-limits.rules` limits unwritten data for hard disks and USB drives.
- `udev/rules.d/60-io-scheduler.rules` selects `bfq` for hard disks only.
- `environment.d/60-nvidia-shader-cache.conf` raises the shader cache to 12 GB. Set it for the whole session, never for one
  app: an app with the default size shrinks the shared cache.
- `smartmontools` watches the disks. Its hook `20-desktop` writes `/run/disk-alert`, and the user unit `disk-alert.path` shows
  it, because `smartd` often warns before the login. `smartd` keeps no state, so a warning comes back on every boot.
- Services get 15 seconds to stop and the journal 500 MB, from drop-ins in `/usr/lib/systemd/`.
- `ufw` blocks incoming connections. `41-firewall.yml` allows forwarding and DNS on `podman+`, because rootful containers
  have no network without it. `rpcbind` is masked; only NFSv3 needs it.

Containers, shell and Tailscale:

- `docker` is `podman-docker`, rootless by default: `DOCKER_HOST` points to the Podman socket of the user. `environment.d`
  sets it for the session and `/etc/fish/conf.d/docker-host.fish` for `fish` over SSH.
- `42-containers.yml` disables the rootful `podman.socket`, because the `podman` upgrade enables it. Never add a group, a
  wider mode or a polkit rule for it, because access to that socket equals root. The image has no `sudo`; `run0 docker`
  asks for the password and needs no socket.
- `tailscale` comes from `https://pkgs.tailscale.com/stable/debian`, suite `sid`. Its source and the Noctalia one are in
  `includes.container`; `10-repos.yml` installs both keys before the only `apt-get update`.
- `samba` is installed but off: `43-samba.yml` disables `smbd`, which the package enables. `smb.conf` only accepts loopback
  and Tailscale addresses and includes `/etc/samba/local.conf`. Shares and user names go in that file, never in the image.
- `/usr/lib/systemd/system-preset/00-vanilla-image.preset` has `ignore *`. The image has no `/etc/machine-id`, so systemd
  applies presets on the first boot, and without this file it enables about 50 units, such as the rootful `podman.socket`,
  `ssh` and `smbd`.
- `micro` is the default editor: `45-editor.yml` sets the `editor` alternative, which root and SSH sessions use, and
  `environment.d/60-editor.conf` sets `EDITOR` for the session.
- Languages and SDKs never go in the image: they come from `mise`, from its own APT repository. `/etc/profile.d/mise.sh`
  and `/etc/fish/conf.d/mise.fish` append the shims to the `PATH` of the session; keep them last, because a Python of
  `mise` must not replace the one of the system. Interactive shells run `mise activate`. The `mise.toml` of this repository
  lists the tools that the checks need.
- `adb` and `fastboot` need no udev package: `70-uaccess.rules` of systemd covers them.

Go:

- A change is done when `golangci-lint fmt --diff`, `golangci-lint run`, `go fix -diff ./...`, `go mod tidy -diff` and
  `go test -race -shuffle=on ./...` are clean. `.golangci.yml` comes from `8-six/pig-crush`, as does the Go style: one
  topic per file, an `x_test.go` beside it and tests named `TestType_Behavior`.
- `cmd/gorun` runs a Go file as a script. It replaces `erning/gorun`, which can run a stale build or the build of another
  script, because it keys its cache by path and date. Keep the key based on the content.
- `gorun` uses the `go` command from `PATH`; the image has no Go. Its cache is `~/.cache/gorun`, and it removes builds that
  were not used for 30 days.
- Scripts are a single file. Packages with more files use `go install`.

1Password:

- The app lives in `/usr/lib/1Password`, because ABRoot replaces `/opt` with a link to `/var/opt` and drops what the image
  puts there. `tmpfiles.d/1password.conf` recreates `/opt/1Password` as a link.
- Both architectures use the latest signed tarball, because the 1Password APT repository has the desktop app for `amd64`
  only. The pinned checksum is for the signing key.
- `sysusers.d/1password.conf` gives the two groups fixed IDs. `custom_allowed_browsers` and the polkit owners
  (`unix-user:1000` to `1009`) are set in the image, because the installer expects existing users.
- `/etc/systemd/user/1password.service` starts it hidden in the tray (`Restart=always`), as for Noctalia and `fcitx5`.
  `40-session.yml` masks the autostart entry that the app creates, because it starts a second instance.
- Flatpak browsers of the Firefox family (Firefox, LibreWolf, Zen, Floorp) use `xdg-native-messaging-proxy`. Each needs
  the D-Bus permission in `/var/lib/flatpak/overrides/` and the preference
  `widget.use-xdg-desktop-portal.native-messaging-proxy = 2`. `tmpfiles.d` writes both; LibreWolf takes the preference
  from `user-tmpfiles.d`, so `systemd-tmpfiles-setup.service` is enabled for users. The app writes the
  native messaging manifest to `~/.mozilla/` itself.
- Do not grant `org.freedesktop.Flatpak` to a browser or add `flatpak-session-helper` to `custom_allowed_browsers`: the
  first lets the browser leave its sandbox, the second makes 1Password trust every Flatpak app that has that permission.
  Chromium does not support the proxy, so Chromium Flatpaks do not connect to the desktop app.

Shipping the image:

- `includes.container/usr/share/abroot/abroot.json` names `8-six/vanilla-image`, so `abroot` updates from this image.
- Workflows build `amd64` on `ubuntu-latest` and `arm64` on `ubuntu-24.04-arm`, push by digest, merge a manifest list and
  attest it. Every push to `main` updates the `latest` tag, which `abroot` follows. A weekly
  build without cache picks up new versions; Debian packages stay on the snapshot of `00-apt-snapshot.yml`. `vib-gh-action` and the base image attestation come from `Vanilla-OS`.
- `just upgrade` runs `cmd/upgrade`, which asks before it updates each pinned version: Debian snapshot, module sources and
  their checksums, Vib, Go image, GitHub Actions and dprint plugins. A new kind of pin needs a check in `check.go`.
- The `differ` workflow of `nvidia-exp-image` needs credentials of the Vanilla OS organization and does not belong here.

Done means `vib build recipe.yml` succeeds, `just build` succeeds when the change touches the image, and
`dprint check` is clean.

## YAML and TOML

dprint formats both. Add by hand the blank lines it keeps but never inserts: between top-level YAML keys, between jobs
and between steps, and between TOML tables and groups of related keys. `go.mod` and `go.sum` change only through `go`
commands.

## Shell scripts

A shell script is glue. Once it parses data, loops over it or handles errors, it becomes a Go program under `cmd/`.
Every `.sh` file has:

- `#!/usr/bin/env bash`, `set -euo pipefail`, `IFS=$'\n\t'` and a header comment with name, purpose and usage.
- `main` as the first function and `main "$@"` as the last line, public functions above `_private` helpers.
- Functions of at most 40 lines, every variable quoted and `local`, `local` and command substitution on separate lines.
- Errors on stderr that say what failed and what to do.
- A bats test for every behavior change, written first.

CI does not check scripts: run shellcheck, `shfmt -d -i 4` and bats locally.
