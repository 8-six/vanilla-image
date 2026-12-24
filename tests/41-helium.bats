#!/usr/bin/env bats
load helpers

@test "helium starts and belongs to root" {
    HOME="${BATS_TEST_TMPDIR}" helium --version | grep -q '^Helium'

    # 1Password refuses a browser that others can change.
    [[ "$(stat -c '%U %a' /usr/lib/helium/helium)" == "root 755" ]]
}

@test "every library of helium exists" {
    run ldd /usr/lib/helium/helium
    [[ "${output}" != *"not found"* ]]
}

@test "the flags of the user replace the ones of the image" {
    local config="${BATS_TEST_TMPDIR}/helium-flags.conf"

    grep -q '^--enable-features=.*VaapiOnNvidiaGPUs' /etc/helium/flags.conf
    grep -qa VaapiOnNvidiaGPUs /usr/lib/helium/helium

    echo '--version' > "${config}"
    XDG_CONFIG_HOME="${BATS_TEST_TMPDIR}" helium | grep -q '^Helium'
}

@test "helium opens links" {
    desktop-file-validate /usr/share/applications/helium.desktop
    XDG_CURRENT_DESKTOP=umbriel HOME="${BATS_TEST_TMPDIR}" gio mime x-scheme-handler/https | head -n 1 | grep -q 'helium.desktop'
}
