#!/usr/bin/env bats
load helpers

setup() {
    export HOME="${BATS_TEST_TMPDIR}"

    mkdir "${BATS_TEST_TMPDIR}/bin"
    PATH="${BATS_TEST_TMPDIR}/bin:${PATH}"
}

fake_flatpak() {
    local driver="$1"

    cat >"${BATS_TEST_TMPDIR}/bin/flatpak" <<EOF
#!/bin/sh
if [ "\$1" = --gl-drivers ]; then
    printf '%s\n' ${driver} default host
else
    echo "\$@"
fi
EOF
    chmod +x "${BATS_TEST_TMPDIR}/bin/flatpak"
}

@test "Flathub has every ref that the login installs" {
    local driver
    local ref
    local refs

    driver="$(installed_version nvidia-driver)"
    driver="${driver%%-*}"
    fake_flatpak "nvidia-${driver//./-}"
    refs="$(user-flatpak-setup | sed -n 's/^install --user --noninteractive //p')"
    rm "${BATS_TEST_TMPDIR}/bin/flatpak"

    [[ "${refs}" == *"GL.nvidia-${driver//./-}//1.4"* && "${refs}" == *"GL32.nvidia-${driver//./-}//1.4"* ]]

    flatpak remote-add --user flathub https://dl.flathub.org/repo/flathub.flatpakrepo
    flatpak remote-ls --user --all --columns=application,branch flathub | tr '\t' '/' >"${BATS_TEST_TMPDIR}/refs"

    for ref in ${refs}; do
        grep -q "^${ref/\/\///}" "${BATS_TEST_TMPDIR}/refs"
    done
}

@test "the login installs no driver without an NVIDIA card" {
    fake_flatpak ""

    run user-flatpak-setup

    [[ "${output}" == *"io.github.kolunmi.Bazaar"* && "${output}" != *nvidia* ]]
}

@test "the login adds the stable and beta remotes and installs from stable" {
    fake_flatpak ""

    run user-flatpak-setup

    [[ "${lines[0]}" == *"remote-add"*" flathub https://dl.flathub.org/repo/"* ]]
    [[ "${lines[1]}" == *"remote-add"*"--prio=0 flathub-beta https://dl.flathub.org/beta-repo/"* ]]
    [[ "${lines[2]}" == "install "* && "${lines[2]}" != *beta* ]]

    rm "${BATS_TEST_TMPDIR}/bin/flatpak"
    flatpak remote-add --user --prio=0 flathub-beta https://dl.flathub.org/beta-repo/flathub-beta.flatpakrepo
    flatpak remotes --user --columns=name | grep -qx flathub-beta
}

@test "the apps install at login, but not for system users and First Setup" {
    is_enabled_for_users flatpak-user-setup.service
    run ! is_enabled flatpak-system-setup.service

    run systemctl --global cat flatpak-user-setup.service
    [[ "${output}" == *'ConditionUser=!@system'* && "${output}" == *'ConditionGroup=!vanilla-first-setup'* ]]
}

@test "Flatpak apps read the Noctalia colors" {
    install -D /etc/skel/.local/share/flatpak/overrides/global "${HOME}/.local/share/flatpak/overrides/global"

    run flatpak override --user --show

    [[ "${output}" == *'xdg-config/gtk-3.0:ro'* && "${output}" == *'xdg-config/gtk-4.0:ro'* ]]
    [[ "${output}" == *'QT_QPA_PLATFORMTHEME=kde'* ]]
}
