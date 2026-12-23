# Vanilla Image

Containerfile for building a personal Vanilla OS image.

> [!CAUTION]
> This image is NOT officially maintained by Vanilla OS.
>
> This image should NOT be used as an "initial image" before [#489](https://github.com/Vanilla-OS/vanilla-installer/pull/489) is merged. Use `abroot rebase` instead.

This image is based on [`vanilla-os/gnome`](https://github.com/Vanilla-OS/desktop-image). It adds the NVIDIA driver, as [`nvidia-exp-image`](https://github.com/Vanilla-OS/nvidia-exp-image) does, and replaces GNOME with the [Noctalia](https://docs.noctalia.dev/) shell on the [Umbriel](https://docs.noctalia.dev/umbriel/) compositor.

## Changes

Desktop:

- Noctalia shell on Umbriel, with Noctalia Greeter on greetd as the login screen
- GDM, GNOME Shell, GNOME Session, GNOME Control Center, Nautilus, IBus and the GNOME apps and services that Noctalia does not use removed
- Fcitx5 as the input method
- GTK and Qt apps follow the Noctalia colors through adw-gtk3, qt5ct and qt6ct
- Luciole as the file manager and for the Open and Save dialogs, with the GTK portal as fallback
- GNOME Keyring unlocks at login and provides the Secret portal
- First Setup runs in its own Umbriel session
- kitty as the default terminal
- Umbriel keybinds after niri, window rules for common apps in `~/.config/umbriel/extra/rules.toml`, Noctalia idle settings, and the US international keyboard layout unless First Setup sets another one

System:

- NVIDIA driver with the open kernel modules, and NVIDIA Container Toolkit
- No unit is enabled on the first boot unless the image enables it
- zram swap with zstd, journal limited to 500 MB, 15 second stop timeout
- BFQ and writeback limits for hard disks and USB drives
- ufw denies incoming traffic, rpcbind masked
- Tailscale
- Samba, disabled until enabled, reachable only over Tailscale; `cifs-utils` to mount shares
- Sunshine, disabled until enabled, reachable over Tailscale and from the local network
- smartd, with a desktop notification when a disk reports a problem
- udiskie mounts removable media and shows a notification
- `vainfo`, `vulkan-tools`, `nvtop` and `lm-sensors` for diagnostics

Apps and games:

- 1Password
- GameMode. First Setup adds new users to the `gamemode` group; add an existing user with `pkexec usermod -aG gamemode "$USER"`
- NVIDIA shader cache of 12 GB without cleanup, and `ntsync` for Proton
- `gorun`, which runs Go files as scripts (needs `go` in `PATH`, for example from a Distrobox or Homebrew)

## Install

```bash
pkexec abroot rebase ghcr.io/8-six/vanilla-image:latest
```

## Keybinds

The Umbriel keybinds follow [niri](https://niri-wm.github.io/niri/). The modifiers have the same meaning in every bind:

| Modifier         | Action            |
| ---------------- | ----------------- |
| `Mod`            | Focus             |
| `Mod+Ctrl`       | Move              |
| `Mod+Shift`      | Focus a monitor   |
| `Mod+Ctrl+Shift` | Move to a monitor |

Unlike niri, `Mod+Down` and `Mod+Up` change the workspace. `Mod+J` and `Mod+K` focus the window below and above.

## Tailscale

`tailscaled` starts at boot. Log in once, and let your user run `tailscale` without root:

```bash
pkexec tailscale up --operator="$USER" --netfilter-mode=off
tailscale status
```

By default, Tailscale adds a firewall rule that accepts all traffic from your tailnet before ufw sees it. `--netfilter-mode=off` leaves the firewall to ufw. If you are already logged in, run `pkexec tailscale set --netfilter-mode=off`. A machine that is an exit node or a subnet router needs those rules, so leave the option out there.

## Samba

Samba is off until you add a share. Only machines in your tailnet can reach it: `smb.conf` allows only Tailscale addresses, and ufw opens port 445 only on `tailscale0`. Other ports stay closed to the tailnet only with `--netfilter-mode=off`, see above.

1. Add one section per folder to `/etc/samba/local.conf`. The file has a commented example.
2. Check the config, set a Samba password for your user and start the server:

   ```bash
   testparm -s /etc/samba/smb.conf
   pkexec smbpasswd -a "$USER"
   pkexec systemctl enable --now smbd.service
   ```

3. From another machine in the tailnet, connect to `smb://<machine-name>/<share>`, where `<machine-name>` is the name in `tailscale status`.

To mount a share of another machine, `cifs-utils` is installed:

```bash
pkexec mount -t cifs //<machine-name>/<share> /mnt -o username="$USER",uid="$(id -u)",gid="$(id -g)"
```

## Sunshine

[Sunshine](https://docs.lizardbyte.dev/projects/sunshine/latest/) streams this machine to [Moonlight](https://moonlight-stream.org/). It is off until you enable it. ufw opens its ports only on `tailscale0` and to private IPv4 networks (`10.0.0.0/8`, `172.16.0.0/12` and `192.168.0.0/16`).

1. Set the user and password of the web UI before the first start. Until they exist, anyone who reaches the web UI can set them:

   ```bash
   read -rsp 'Password: ' password && sunshine --creds "$USER" "$password"; unset password
   ```

2. Start it now and at each login:

   ```bash
   systemctl --user enable --now app-dev.lizardbyte.app.Sunshine.service
   ```

3. In Moonlight, add the machine by its IP address on the local network or by its name in `tailscale status`. Enter the PIN that Moonlight shows in the web UI, under **PIN**.

Sunshine runs only while you are logged in. To stop it, run `systemctl --user disable --now app-dev.lizardbyte.app.Sunshine.service`.

### HTTPS

The web UI always uses HTTPS. At `https://localhost:47990` and `https://<ip-address>:47990`, the certificate is self-signed, so the browser shows a warning once.

For a certificate that browsers trust, let Tailscale serve the web UI. Turn on MagicDNS and HTTPS certificates in the [DNS page](https://login.tailscale.com/admin/dns) of Tailscale first. The name of the machine then appears in a public certificate log.

1. Serve the web UI to your tailnet:

   ```bash
   tailscale serve --bg https+insecure://localhost:47990
   ```

2. Add the address that the command prints, without the last `/`, to `~/.config/sunshine/sunshine.conf`. Without this line, Sunshine refuses changes from that address:

   ```ini
   csrf_allowed_origins = https://<machine-name>.<tailnet>.ts.net
   ```

3. Restart Sunshine:

   ```bash
   systemctl --user restart app-dev.lizardbyte.app.Sunshine.service
   ```

Do not set the Tailscale certificate as `cert` in Sunshine. Moonlight pairs with that certificate, and it changes every few months.

## Build

```bash
just build
```

`just vib <args>` runs Vib at the version of `recipe.yml`, and installs it in `~/.local/bin` and its plugins in `plugins/` when they are missing. `just build` uses it, then builds the image with Podman.

The recipe has two main stages:

- `base` has the slow steps: the Debian snapshot, the upgrade, the kernel and the NVIDIA driver (`modules/00-*` to `modules/03-*`).
- `build` adds `includes.container` and the other modules. A change there does not rebuild `base`.

Podman reuses both stages until a file changes. To get new versions of the packages, build with `just build --no-cache`.

## Test

```bash
just test
```

The tests in `tests/` run inside the built image, one file per module, with bats from the `bats/bats` image. The recipe does not run them. The workflow does, together with the Go tests of `cmd/` (`go -C cmd test ./...`), and publishes the image only when they pass.

Each week, the workflow builds with the newest Debian snapshot and commits it when the tests pass. `just upgrade` updates the other pinned versions.

## License

[GPL-3.0](LICENSE)

## Verify Image Build Provenance Attestation

All the image builds/pushes are attested for build provenance and integrity using the [attest](https://github.com/actions/attest) action. The attestations can be verified [here](https://github.com/8-six/vanilla-image/attestations) or by having the latest version of [GitHub CLI](https://github.com/cli/cli/releases/latest) installed in your system. Then, execute the following command:

```sh
gh attestation verify oci://ghcr.io/8-six/vanilla-image:latest --owner 8-six
```
