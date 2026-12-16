# Vanilla Image

Custom [Vanilla OS](https://vanillaos.org) image built with [Vib](https://github.com/Vanilla-OS/vib).

It replaces GNOME with the [Umbriel](https://docs.noctalia.dev/umbriel/) compositor and the Noctalia shell, on top of the image built from [`Vanilla-OS/nvidia-exp-image`](https://github.com/Vanilla-OS/nvidia-exp-image)
(`ghcr.io/vanilla-os/gnome-nvidia-modern`) as its base. Add modules to `recipe.yml` to customize it.

## 1Password

1Password starts in the tray at login; `Ctrl+Shift+Space` opens Quick Access. The browser extension connects to it from the
Firefox, LibreWolf, Zen and Floorp Flatpaks. Chromium-based Flatpaks cannot connect.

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

## Containers

`docker` and `docker compose` use rootless Podman. For a container that needs root, use `run0 docker`.

## Network

`ufw` blocks incoming connections. Tailscale is installed; connect with `run0 tailscale up`.

## Build

```bash
just build
```
