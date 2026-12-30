# Vanilla Image

A personal Vanilla OS image, built with [Vib](https://github.com/Vanilla-OS/Vib).

> [!CAUTION]
> This image is NOT officially maintained by Vanilla OS.
>
> This image should NOT be used as an "initial image" before [#489](https://github.com/Vanilla-OS/vanilla-installer/pull/489) is merged. Use `abroot rebase` instead.

This image is based on [`vanilla-os/gnome`](https://github.com/Vanilla-OS/desktop-image). It adds the NVIDIA driver, as [`nvidia-exp-image`](https://github.com/Vanilla-OS/nvidia-exp-image) does, and replaces GNOME with Noctalia.

## Changes

| Area | What this image has |
| --- | --- |
| Desktop | [Noctalia](https://docs.noctalia.dev/) on [Umbriel](https://docs.noctalia.dev/umbriel/), without GNOME |
| Login | Noctalia Greeter, at the highest refresh rate of the monitor |
| Theme | GTK, Qt and Flatpak apps follow the Noctalia colors |
| Languages | English and Portuguese (Brazil), without Chinese, Japanese and Korean fonts |
| Files and terminal | Luciole and kitty |
| Input | Fcitx5, US international keyboard by default |
| Apps | Bazaar as the app store, with Flathub and Flathub Beta; 1Password, with its CLI. No browser |
| NVIDIA | Open kernel modules, Container Toolkit, 12 GB shader cache, matching driver for Flatpak apps |
| Games | GameMode, `ntsync` for Proton, a `steam` command for the Flatpak app |
| Remote | Tailscale on; Samba and Sunshine installed, off until you enable them |
| Firewall | ufw denies incoming traffic |
| Disks | smartd warnings on the desktop, udiskie for removable media, BFQ for hard disks and USB drives |
| Memory | zram swap with zstd |
| Command line | fish, git, dig and mtr. Install other tools in your home folder or in a container |
| Diagnostics | lm-sensors, nvtop, vainfo, vulkan-tools |

## Install

```bash
pkexec abroot rebase ghcr.io/8-six/vanilla-image:latest
```

After the restart, a user created before the rebase needs the default files of this image and the `gamemode` group:

```bash
cp -r --update=none /etc/skel/. ~/
pkexec usermod -aG gamemode "$USER"
```

## Tailscale

Log in once:

```bash
pkexec tailscale up --operator="$USER" --netfilter-mode=off
```

Without `--netfilter-mode=off`, Tailscale accepts all traffic from your tailnet before ufw sees it. Do not use the option on an exit node or a subnet router.

## Samba

Your tailnet and private IPv4 networks can reach Samba. Add a section for each folder to `/etc/samba/local.conf`, then run:

```bash
pkexec smbpasswd -a "$USER"
pkexec systemctl enable --now smbd.service
```

To mount a share of another machine:

```bash
pkexec mount -t cifs //<machine-name>/<share> /mnt -o username="$USER",uid="$(id -u)",gid="$(id -g)"
```

## Sunshine

The networks that can reach Samba can also stream from Sunshine. Only this machine can open the web UI. Set its password before the first start:

```bash
sunshine --creds <user> <password>
systemctl --user enable --now app-dev.lizardbyte.app.Sunshine.service
```

Add the machine in [Moonlight](https://moonlight-stream.org/) and enter its PIN at `https://localhost:47990`.

Umbriel creates a virtual monitor for each stream, at the resolution and frame rate of the client. Steam Big Picture and Proton games open on it. With `PROTON_USE_WAYLAND=1`, also set `WAYLANDDRV_PRIMARY_MONITOR=sunshine` in the launch options of the game.

If you already have a `~/.config/sunshine/sunshine.conf`, copy the lines of `/usr/share/vanilla-image/sunshine.conf` into it and restart Sunshine.

## 1Password CLI

`op` signs in through the app. In the app, turn on `Settings > Security > Unlock using system authentication` and `Settings > Developer > Integrate with 1Password CLI`, then test it:

```bash
op vault list
```

## 1Password in the browser

In the app, turn on `Settings > Browser > Connect with 1Password in the browser`. Chrome, Chromium and Firefox from packages need nothing else.

1Password does not support Flatpak browsers. This command connects one with a workaround, and `disable` undoes it:

```bash
1password-flatpak enable org.mozilla.firefox
```

> [!WARNING]
> A Chromium browser gets permission to run any command outside its sandbox. Firefox gets access only to the native messaging hosts. In both cases, 1Password also accepts the other Flatpak apps that have the same permission.

If Firefox does not connect, set `widget.use-xdg-desktop-portal.native-messaging-proxy` to `1` in `about:config`.

## Flathub Beta

The apps of the image come from the stable remote. To install a beta app:

```bash
flatpak install --user flathub-beta <app ID>
```

## Development

```bash
just build    # build the image with Vib and Podman
just test     # run the tests inside the image
just upgrade  # update the pinned versions
```

## License

[GPL-3.0](LICENSE)

## Verify the build provenance

```bash
gh attestation verify oci://ghcr.io/8-six/vanilla-image:latest --owner 8-six
```
