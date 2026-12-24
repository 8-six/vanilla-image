#!/usr/bin/env bats
load helpers

@test "Bazaar replaces GNOME Software" {
    run ! is_installed gnome-software
    is_installed flatpak
    is_installed fwupd
    is_enabled_for_users flatpak-preinstall.service
}

@test "the preinstall unit parses and flatpak has the command" {
    XDG_RUNTIME_DIR="${BATS_TEST_TMPDIR}" systemd-analyze --user --man=no verify /usr/lib/systemd/user/flatpak-preinstall.service
    flatpak preinstall --help | grep -q -- '--noninteractive'
    grep -qx '\[Flatpak Preinstall io.github.kolunmi.Bazaar\]' /usr/share/flatpak/preinstall.d/bazaar.preinstall
}
