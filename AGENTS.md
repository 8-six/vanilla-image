## Vib image

This repository is a Vanilla OS image built by Vib 1.1 (`vibversion: 1.1.0`) from `recipe.yml`. `just build` installs
Vib when missing, writes the git-ignored `Containerfile` and builds it with Podman. The recipe uses
`ghcr.io/vanilla-os/gnome-nvidia-modern:latest`, the image of `Vanilla-OS/nvidia-exp-image`, as its `base`. Vib cannot
import a whole recipe, so reuse comes from that base image and from remote modules. Docs:
`https://github.com/Vanilla-OS/vib/tree/main/docs/articles/en`.

Layout, created only when needed:

- `modules/`: one module per YAML file, named `NN-purpose.yml`.
- `includes.container/`: a filesystem tree copied to `/` of the image when the stage sets `addincludes: true`.
- `plugins/`: project plugins, git-ignored; shared plugins live in `/usr/share/vib/plugins/`.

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

Shipping the image:

- `abroot.json` in the base points at the upstream image. Updates reach this image only after `includes.container` ships
  an `abroot.json` whose `name` is `8-six/vanilla-image`.
- Workflows build `amd64` on `ubuntu-latest` and `arm64` on `ubuntu-24.04-arm`, push by digest, merge a manifest list and
  attest it. `vib-gh-action` and the base image attestation come from `Vanilla-OS`.
- The `differ` workflow of `nvidia-exp-image` needs credentials of the Vanilla OS organization and does not belong here.

Done means `vib build recipe.yml` succeeds, `just build` succeeds when the change touches the image, and
`dprint check` is clean.

## YAML and TOML

dprint formats both. Add by hand the blank lines it keeps but never inserts: between top-level YAML keys, between jobs
and between steps, and between TOML tables and groups of related keys. `go.mod` and `go.sum` change only through `go`
commands, and CI runs `go mod tidy -diff`.

## Shell scripts

A shell script is glue. Once it parses data, loops over it or handles errors, it becomes a Go program under `cmd/`.
Every `.sh` file has:

- `#!/usr/bin/env bash`, `set -euo pipefail`, `IFS=$'\n\t'` and a header comment with name, purpose and usage.
- `main` as the first function and `main "$@"` as the last line, public functions above `_private` helpers.
- Functions of at most 40 lines, every variable quoted and `local`, `local` and command substitution on separate lines.
- Errors on stderr that say what failed and what to do.
- A bats test for every behavior change, written first.

CI runs shellcheck, `shfmt -d -i 4` and bats.
