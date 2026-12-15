# Vanilla Image

Custom [Vanilla OS](https://vanillaos.org) image built with [Vib](https://github.com/Vanilla-OS/vib).

It replaces GNOME with the [Umbriel](https://docs.noctalia.dev/umbriel/) compositor and the Noctalia shell, on top of the image built from [`Vanilla-OS/nvidia-exp-image`](https://github.com/Vanilla-OS/nvidia-exp-image)
(`ghcr.io/vanilla-os/gnome-nvidia-modern`) as its base. Add modules to `recipe.yml` to customize it.

## 1Password

1Password starts in the tray at login; `Ctrl+Shift+Space` opens Quick Access. The browser extension connects to it from the
Firefox, LibreWolf, Zen and Floorp Flatpaks. Chromium-based Flatpaks cannot connect.

## Build

```bash
vib build recipe.yml
podman image build -t vanilla-image .
```
