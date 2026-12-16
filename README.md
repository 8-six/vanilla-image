# Vanilla Image

Custom [Vanilla OS](https://vanillaos.org) image built with [Vib](https://github.com/Vanilla-OS/vib).

It replaces GNOME with the [Umbriel](https://docs.noctalia.dev/umbriel/) compositor and the Noctalia shell, on top of the image built from [`Vanilla-OS/nvidia-exp-image`](https://github.com/Vanilla-OS/nvidia-exp-image)
(`ghcr.io/vanilla-os/gnome-nvidia-modern`) as its base. Add modules to `recipe.yml` to customize it.

- **1Password** starts in the tray at login; `Ctrl+Shift+Space` opens Quick Access. The browser extension works in the
  Firefox, LibreWolf, Zen and Floorp Flatpaks, but not in Chromium-based ones.
- **Containers**: `docker` and `docker compose` use rootless Podman. For a container that needs root, use `run0 docker`.
- **Devtools**: `ripgrep`, `fd`, `fzf`, `gh`, `just`, `shellcheck` and others are in the image. Languages come from
  [mise](https://mise.jdx.dev): `mise use -g go` sets a default version, `mise use node@24` sets one for the project in the
  current directory, and `mise install` installs what its `mise.toml` lists. Open a new terminal after the first install.
- **Editors and AI tools** go in the home, where they update themselves: [Zed](https://zed.dev/docs/linux),
  [Claude Code](https://code.claude.com/docs/en/setup) and [OpenCode](https://opencode.ai/docs/).
- **Disks**: a notification warns when a disk reports problems. `run0 smartctl -a /dev/sda` shows the details.
- **Network**: `ufw` blocks incoming connections. Tailscale is installed; connect with `run0 tailscale up`.

## Go scripts

`gorun` runs a Go file as a script. It needs `go` in `PATH`, for example from `mise use -g go`. Modules are declared in
comments:

```go
#!/usr/bin/env gorun
// go.mod >>>
// :module script
// :go 1.27
// :require rsc.io/quote v1.5.2
// <<< go.mod

package main

import "rsc.io/quote"

func main() { println(quote.Go()) }
```

Add a `go.sum` section in the same way to pin the checksums, and `go.env` for build variables such as `CGO_ENABLED=1`.

## File sharing

Samba is installed but off, and the image shares nothing. To share a folder with your phone or another computer over
Tailscale:

1. Create the folder and describe the share in `/etc/samba/local.conf`. The image does not have this file, so updates keep
   it. `run0 micro /etc/samba/local.conf` opens it as root:

   ```ini
   [files]
   path = /home/YOUR_USER/Shared
   read only = no
   valid users = YOUR_USER
   ```

2. Set a Samba password, which is separate from the login password, and start the service:

   ```bash
   mkdir -p ~/Shared
   run0 smbpasswd -a "$USER"
   run0 systemctl enable --now smbd
   ```

3. On the other device, connect to Tailscale and open `smb://TAILSCALE_IP/files` with that user and password.
   `tailscale ip -4` prints the address.

After a change to `local.conf`, check it with `testparm` and run `run0 systemctl restart smbd`. To turn sharing off, run
`run0 systemctl disable --now smbd`.

Samba only accepts connections from this computer and from Tailscale addresses. Share a folder instead of the whole home,
which has SSH keys and browser profiles.

## Build

```bash
just build
```

To update the pinned versions, run `just upgrade`. It needs Go, shows each update of the modules, the recipe, the
workflows and dprint, and asks before it changes a file.
