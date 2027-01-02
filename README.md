# Pollen Desktop

A personal Vanilla OS image with the [Pollen](https://pollendesktop.com/) desktop, built with [Vib](https://github.com/Vanilla-OS/Vib).

> [!CAUTION]
> This image is NOT officially maintained by Vanilla OS.
>
> This image should NOT be used as an "initial image" before [#489](https://github.com/Vanilla-OS/vanilla-installer/pull/489) is merged. Use `abroot rebase` instead.

This image is based on [`vanilla-os/gnome`](https://github.com/Vanilla-OS/desktop-image). It adds the NVIDIA driver, as [`nvidia-exp-image`](https://github.com/Vanilla-OS/nvidia-exp-image) does, and replaces GNOME with Pollen. The [`main`](https://github.com/8-six/vanilla-image) branch has the same image with Noctalia.

## Changes

| Area | What this image has |
| --- | --- |
| Desktop | [Pollen](https://pollendesktop.com/docs/), built from its latest commit because it has no release yet, without GNOME |
| Login | Pollen Greeter, which its authors still call experimental |
| Fonts | Without Chinese, Japanese and Korean fonts |
| Files and terminal | Luciole and kitty |
| Input | Fcitx5, US international keyboard by default. Change it with `localectl set-x11-keymap` |
| Apps | Bazaar as the app store, with Flathub; 1Password, with its CLI. No browser |
| NVIDIA | Open kernel modules, Container Toolkit, 12 GB shader cache, matching driver for Flatpak apps |
| Games | GameMode, `ntsync` for Proton |
| Remote | Tailscale on; Samba and Sunshine installed, off until you enable them |
| Firewall | ufw denies incoming traffic |
| Disks | smartd warnings on the desktop, udiskie for removable media, BFQ for hard disks and USB drives |
| Memory | zram swap with zstd |
| Command line | fish and git. Install other tools in your home folder or in a container |
| Diagnostics | lm-sensors |
| Network | NFS, SMB and OpenVPN. Without the other VPN plugins and mobile broadband |

## Install

```bash
pkexec abroot rebase ghcr.io/8-six/pollen-desktop:latest
```

After the restart, a user created before the rebase needs the `gamemode` group and the keyboard of this image:

```bash
localectl set-x11-keymap us pc105 intl
pkexec usermod -aG gamemode "$USER"
```

If you come from the image with Noctalia, also remove what it left in your home folder. These files would hide the colors of Pollen:

```bash
rm -f ~/.config/kdeglobals ~/.config/qt{5,6}ct/qt{5,6}ct.conf
```

In `~/.config/umbriel/config.toml`, change the first `include` to the one of the [Sunshine](#sunshine) example, and the shortcuts that run `noctalia msg` to their [`pollen-msg` equivalents](https://pollendesktop.com/docs/).

## Tailscale

Log in once:

```bash
pkexec tailscale up --operator="$USER" --netfilter-mode=off
```

Without `--netfilter-mode=off`, Tailscale accepts all traffic from your tailnet before ufw sees it. Do not use the option on an exit node or a subnet router.

## SSH

The SSH server is installed, off and without host keys. Create the keys before the first start, then open the port to your tailnet:

```bash
pkexec ssh-keygen -A
pkexec systemctl enable --now ssh.service
pkexec ufw allow in on tailscale0 to any port 22 proto tcp
```

## OpenVPN

Import the profile of your VPN provider, then connect:

```bash
nmcli connection import type openvpn file <profile>.ovpn
nmcli --ask connection up <profile>
```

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

Umbriel creates a virtual monitor for each stream, at the resolution and frame rate of the client. To open Steam Big Picture and Proton games on it, add the rules below to `~/.config/umbriel/config.toml`. Your file replaces the default one, so keep the first `include`:

```toml
[include]
files = ["/usr/share/pollen-session/umbriel.toml"]

[include.optional]
files = ["$XDG_RUNTIME_DIR/umbriel-sunshine.toml"]

[[window_rule]]
match.app_id = "^steam$"
match.title = "[Bb]ig [Pp]icture"
default_output = "sunshine"
default_fullscreen = true

[[window_rule]]
match.app_id = "^steam_app_"
default_output = "sunshine"
```
 With `PROTON_USE_WAYLAND=1`, also set `WAYLANDDRV_PRIMARY_MONITOR=sunshine` in the launch options of the game.

If you already have a `~/.config/sunshine/sunshine.conf`, copy the lines of `/usr/share/vanilla-image/sunshine.conf` into it and restart Sunshine.

## Pollen

Each app starts in its own systemd scope, outside the protection that Pollen has when the memory runs out. Pollen also has its own authentication agent, so the system authentication of 1Password needs no setup.

### Login screen

To use your wallpaper, your colors and the mode of your monitors on the login screen, turn on `Settings > Power & Security > Login Screen > Match desktop appearance`.

### App colors

In `Settings > Look & Feel > App theming`, turn on GTK and Qt in the built-in templates. Then select `adw-gtk3` or `adw-gtk3-dark` as the GTK theme and `Pollen` as the Qt color scheme, and restart the open apps. This works for system and Flatpak apps. Two cases need you:

- **Qt apps in a container** need the Wayland plugin inside it. For `vso`, run `vso native install qt6-wayland`.
- **Apps that run as root**, such as with `pkexec`, keep their default colors.

Do not set `QT_QPA_PLATFORMTHEME` yourself: it replaces the one of Pollen.

The first login creates the file below when it does not exist. If you had one before, copy it by hand:

```bash
cp /usr/share/vanilla-image/flatpak-overrides ~/.local/share/flatpak/overrides/global
```

Do not use `nwg-look`: by default it replaces `~/.config/gtk-4.0/gtk.css` and removes the colors of Pollen.

## 1Password

To hide the app from screen captures and streams, add this rule to `~/.config/umbriel/config.toml`, after the `include` of the [Sunshine](#sunshine) example:

```toml
[[window_rule]]
match.app_id = "^com\\.onepassword\\.OnePassword$"
block_capture = true
```

Electron apps only use the keyring on desktops that they know. If 1Password asks for your two-factor code at every start, also add:

```toml
[environment]
GNOME_DESKTOP_SESSION_ID = "this-is-deprecated"
```

## 1Password CLI

`op` signs in through the app. In the app, turn on `Settings > Security > Unlock using system authentication` and `Settings > Developer > Integrate with 1Password CLI`, then test it:

```bash
op vault list
```

## 1Password in the browser

In the app, turn on `Settings > Browser > Connect with 1Password in the browser`. Chrome, Chromium and Firefox from packages need nothing else.

1Password does not support browsers in Flatpak or in containers. `op-browser` connects them with a workaround, and `disable` undoes it. Open the browser once, close it, then run:

```bash
op-browser enable io.gitlab.librewolf-community # a Flatpak browser
op-browser enable vso                           # every browser installed with vso
op-browser enable apx-<subsystem>               # every browser of an Apx subsystem
```

Run the command again if you create a new Firefox profile, or a new container.

> [!WARNING]
> A Flatpak Chromium browser gets permission to run any command outside its sandbox; containers already have it. Firefox gets access only to the native messaging hosts. In all cases, 1Password also accepts the other apps that connect in the same way.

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
gh attestation verify oci://ghcr.io/8-six/pollen-desktop:latest --owner 8-six
```
