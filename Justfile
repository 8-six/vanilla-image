set minimum-version := '1.59.0'

set lazy

set default-list
set default-script

set shell := ['bash', '-euo', 'pipefail', '-c']
set script-interpreter := ['bash', '-euo', 'pipefail']

image := 'vanilla-image'

# Build the Containerfile with Vib and the image with Podman
build: _install-vib _install-plugins
    vib build recipe.yml
    {{ require('podman') }} image build -t {{ quote(image) }} .

# Look for newer versions of what the repository pins and ask before each change
upgrade:
    {{ require('go') }} run ./cmd/upgrade

_install-vib:
    if command -v vib > /dev/null; then
        exit 0
    fi

    case "$(uname -m)" in
        x86_64) arch=amd64 ;;
        aarch64) arch=arm64 ;;
        *)
            echo "unsupported architecture: $(uname -m)" >&2
            exit 1
            ;;
    esac

    bin_dir="$HOME/.local/bin"
    mkdir -p "$bin_dir"
    {{ require('curl') }} -fsSL -o "$bin_dir/vib" \
        "https://github.com/Vanilla-OS/Vib/releases/latest/download/vib-$arch"
    chmod +x "$bin_dir/vib"

    if ! [[ ":$PATH:" == *":$bin_dir:"* ]]; then
        echo "add $bin_dir to PATH, then run just build again" >&2
        exit 1
    fi

_install-plugins:
    if [[ -d plugins ]]; then
        exit 0
    fi

    case "$(uname -m)" in
        x86_64) arch=amd64 ;;
        aarch64) arch=arm64 ;;
        *)
            echo "unsupported architecture: $(uname -m)" >&2
            exit 1
            ;;
    esac

    mkdir -p plugins
    {{ require('curl') }} -fsSL \
        "https://github.com/Vanilla-OS/Vib/releases/latest/download/plugins-$arch.tar.gz" |
        tar -xz -C plugins --strip-components=2
