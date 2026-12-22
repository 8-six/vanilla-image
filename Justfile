set minimum-version := '1.59.0'

set lazy

set default-list
set default-script

set script-interpreter := ['bash', '-euo', 'pipefail']

curl := require("curl")
go := require("go")
podman := require("podman")

image := 'localhost/vanilla-image'

vib := home_directory() / '.local/bin/vib'
vib_version := `sed -n 's/^vibversion: //p' recipe.yml`
vib_release := 'https://github.com/Vanilla-OS/Vib/releases/download/v' + vib_version

# Build the Containerfile with Vib and the image with Podman
build: (vib "build" "--arch" "amd64" "recipe.yml")
    {{ podman }} image build --target build -t {{ quote(image) }} .

# Run the tests inside the image with bats from its image
test image=image:
    # An image mount needs the image in local storage.
    {{ podman }} image pull -q docker.io/bats/bats:latest > /dev/null

    {{ podman }} run --rm --security-opt label=disable -v ./tests:/tests:ro \
        --mount type=image,source=docker.io/bats/bats:latest,destination=/bats \
        --entrypoint /bats/opt/bats/bin/bats {{ quote(image) }} /tests

# Look for newer versions of what the repository pins and ask before each change
upgrade:
    {{ go }} -C cmd run ./upgrade ..

# Run Vib at the version of recipe.yml. Installs it in ~/.local/bin, and its plugins in plugins/, when missing or of another version.
[positional-arguments]
vib *args:
    if [[ "$({{ quote(vib) }} --version 2>/dev/null)" != "vib version {{ vib_version }}" ||
        "$(cat plugins/.version 2>/dev/null)" != {{ quote(vib_version) }} ]]; then
        tmp="$(mktemp -d)"
        trap 'rm -rf "$tmp"' EXIT

        {{ curl }} -fsSL --output-dir "$tmp" --remote-name-all '{{ vib_release }}/{vib-amd64,plugins-amd64.tar.gz}'
        (cd "$tmp" && sha256sum --check --quiet {{ quote(justfile_directory() / 'vib.sha256') }})

        install -D -m 755 "$tmp/vib-amd64" {{ quote(vib) }}
        rm -rf plugins
        mkdir plugins
        tar -xzf "$tmp/plugins-amd64.tar.gz" -C plugins --strip-components=2
        echo {{ quote(vib_version) }} > plugins/.version
    fi

    {{ quote(vib) }} "$@"
