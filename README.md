# Vanilla Image

Containerfile for building a personal Vanilla OS image.

> [!CAUTION]
> This image is NOT officially maintained by Vanilla OS.
>
> This image should NOT be used as an "initial image" before [#489](https://github.com/Vanilla-OS/vanilla-installer/pull/489) is merged. Use `abroot rebase` instead.

This image is based on [`vanilla-os/gnome`](https://github.com/Vanilla-OS/desktop-image). It adds the NVIDIA driver, as [`nvidia-exp-image`](https://github.com/Vanilla-OS/nvidia-exp-image) does, and replaces GNOME with Noctalia.

## Changes

| Area | What this image has |
| --- | --- |
| **Desktop** | [Noctalia](https://docs.noctalia.dev/) on [Umbriel](https://docs.noctalia.dev/umbriel/), without GNOME |
| **Login** | Noctalia Greeter, at the highest refresh rate of the monitor |
| **Display** | Each monitor at its highest refresh rate, VRR off |
| **Theme** | GTK, Qt and Flatpak apps follow the Noctalia colors |
| **Files and terminal** | Luciole and kitty |
| **Input** | Fcitx5, US international keyboard by default |
| **Apps** | Bazaar as the app store, Flatseal, Helium as the browser, 1Password connected to Helium, with its CLI |
| **NVIDIA** | Open kernel modules, Container Toolkit, 12 GB shader cache, matching driver for Flatpak apps |
| **Games** | Steam, Lutris, Heroic, Prism Launcher, Nadare, Sober, ProtonPlus, MangoHud, gamescope, GPU Screen Recorder, GameMode, `ntsync` for Proton |
| **Remote** | Tailscale on; Samba and Sunshine installed, off until you enable them |
| **Firewall** | ufw denies incoming traffic |
| **Disks** | smartd warnings on the desktop, udiskie for removable media, BFQ for hard disks and USB drives |
| **Memory** | zram swap with zstd |
| **Shell** | fish, with [aliases](includes.container/usr/share/fish/vendor_conf.d/vanilla-image.fish) for the developer tools; [mise](https://mise.jdx.dev/) and direnv also in bash |
| **Developer tools** | The [command line tools](modules/33-devtools.yml) that are useful in every project; languages come from mise |
| **Diagnostics** | `lm-sensors`, `nvtop`, `vainfo`, `vulkan-tools` |

## Install

```bash
pkexec abroot rebase ghcr.io/8-six/vanilla-image:latest
```

After the restart, a user created before the rebase needs the default files of this image, the `gamemode` group and fish as the shell:

```bash
cp -r --update=none /etc/skel/. ~/
pkexec usermod -aG gamemode -s /usr/bin/fish "$USER"
```

## Tailscale

Log in once:

```bash
pkexec tailscale up --operator="$USER" --netfilter-mode=off
```

Without `--netfilter-mode=off`, Tailscale accepts all traffic from your tailnet before ufw sees it. Leave the option out on an exit node or a subnet router.

## Samba

Reachable from your tailnet and private IPv4 networks. Add a section per folder to `/etc/samba/local.conf`, then:

```bash
pkexec smbpasswd -a "$USER"
pkexec systemctl enable --now smbd.service
```

To mount a share of another machine:

```bash
pkexec mount -t cifs //<machine-name>/<share> /mnt -o username="$USER",uid="$(id -u)",gid="$(id -g)"
```

## Games

The first login downloads the [Flatpak apps](includes.container/usr/share/vanilla-image/flatpak-apps). An app that you remove does not come back.

Discord is not installed. Discord and Vesktop, native or Flatpak, receive the status of native and Flatpak games. A Windows game that sends its own status also needs [rpc-bridge](https://github.com/EnderIce2/rpc-bridge) in its Wine prefix.

## Display

The session sets the highest refresh rate that each monitor has at its native resolution. A `mode` in your `~/.config/umbriel/config.toml` wins. If you add it during a session, log in again to apply it.

## Sunshine

Reachable from the same networks as Samba. Set the password of the web UI before the first start, or anyone who reaches it can:

```bash
sunshine --creds <user> <password>
systemctl --user enable --now app-dev.lizardbyte.app.Sunshine.service
```

Add the machine in [Moonlight](https://moonlight-stream.org/) and enter its PIN at `https://localhost:47990`.

Each stream gets its own virtual monitor, at the resolution and frame rate of the client. Steam Big Picture and Proton games open on it. With `PROTON_USE_WAYLAND=1`, also set `WAYLANDDRV_PRIMARY_MONITOR=sunshine` in the launch options of the game.

If you already have a `~/.config/sunshine/sunshine.conf`, copy the lines of `/usr/share/vanilla-image/sunshine.conf` into it and restart Sunshine.

## 1Password CLI

`op` signs in through the app. In the app, turn on `Settings > Security > Unlock using system authentication` and `Settings > Developer > Integrate with 1Password CLI`, then test it:

```bash
op vault list
```

## Helium

To unlock the 1Password extension with the app, turn on `Settings > Browser > Connect with 1Password in the browser` in the app.

If a video is black or Helium crashes, create an empty `~/.config/helium-flags.conf` to turn off the NVIDIA video decoding.

## Development

```bash
just build    # build the image with Vib and Podman
just test     # run the tests inside the image
just upgrade  # update the pinned versions
```

## License

[GPL-3.0](LICENSE)

## Verify Image Build Provenance Attestation

```sh
gh attestation verify oci://ghcr.io/8-six/vanilla-image:latest --owner 8-six
```
