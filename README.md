# Vanilla Image

Custom [Vanilla OS](https://vanillaos.org) image built with [Vib](https://github.com/Vanilla-OS/vib).

It replaces GNOME with the [Umbriel](https://docs.noctalia.dev/umbriel/) compositor and the Noctalia shell, on top of the image built from [`Vanilla-OS/nvidia-exp-image`](https://github.com/Vanilla-OS/nvidia-exp-image)
(`ghcr.io/vanilla-os/gnome-nvidia-modern`) as its base. Add modules to `recipe.yml` to customize it.

## Build

```bash
vib build recipe.yml
podman image build -t vanilla-image .
```
