#!/usr/bin/env bats
load helpers

readonly APPS=/usr/share/vanilla-image/flatpak-apps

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
    refs+=" $(awk 'NF == 1' "${APPS}")"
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

    [[ "${lines[1]}" == *"adw-gtk3"* && "${lines[1]}" != *nvidia* ]]
}

@test "the apps outside Flathub have a flatpakref with their name" {
    local app
    local url

    while read -r app url; do
        curl -fsSL "${url}" | grep -qx "Name=${app}"
    done < <(awk 'NF == 2' "${APPS}")
}

@test "the login installs each app once, and retries the ones that failed" {
    cat >"${BATS_TEST_TMPDIR}/bin/flatpak" <<'EOF'
#!/bin/sh
echo "$@" >>"$HOME/calls"
case "$*" in
'info --user '[!-]*) exit 1 ;;
'install '*org.vinegarhq.Sober) [ -e "$HOME/online" ] ;;
esac
EOF
    chmod +x "${BATS_TEST_TMPDIR}/bin/flatpak"

    run ! /usr/libexec/vanilla-image/flatpak-setup
    grep -qx 'install --user --noninteractive flathub com.valvesoftware.Steam' "${HOME}/calls"
    grep -qx 'install --user --noninteractive https://flatpak.nadare.app/nadare.flatpakref' "${HOME}/calls"

    rm "${HOME}/calls"
    touch "${HOME}/online"
    /usr/libexec/vanilla-image/flatpak-setup

    grep -qx 'install --user --noninteractive flathub org.vinegarhq.Sober' "${HOME}/calls"
    run ! grep -qE '^install .*(Steam|nadare)' "${HOME}/calls"
}

@test "MangoHud and gamescope follow the runtime of each app" {
    cat >"${BATS_TEST_TMPDIR}/bin/flatpak" <<'EOF'
#!/bin/sh
echo "$@" >>"$HOME/calls"
case "$*" in
'info --user --show-runtime org.prismlauncher.PrismLauncher') echo org.kde.Platform/x86_64/6.10 ;;
'info --user --show-runtime '*) echo org.freedesktop.Platform/x86_64/26.08 ;;
*'--show-metadata org.kde.Platform'*)
    printf '[Extension org.freedesktop.Platform.GL]\nversion=1.4\n\n'
    printf '[Extension org.freedesktop.Platform.VulkanLayer]\nversion=25.08\n\n'
    ;;
*'--show-metadata '*) printf '[Extension org.freedesktop.Platform.VulkanLayer]\nversion = 26.08\n\n' ;;
esac
EOF
    chmod +x "${BATS_TEST_TMPDIR}/bin/flatpak"

    /usr/libexec/vanilla-image/flatpak-setup

    [[ "$(grep -oE '(MangoHud|gamescope)//[0-9.]+' "${HOME}/calls" | xargs)" == \
        "MangoHud//25.08 gamescope//25.08 MangoHud//26.08 gamescope//26.08" ]]
}

@test "the apps install at login, but not for system users and First Setup" {
    is_enabled_for_users flatpak-user-setup.service
    run ! is_enabled flatpak-system-setup.service

    run systemctl --global cat flatpak-user-setup.service
    [[ "${output}" == *'ExecStart=/usr/libexec/vanilla-image/flatpak-setup'* ]]
    [[ "${output}" == *'ConditionUser=!@system'* && "${output}" == *'ConditionGroup=!vanilla-first-setup'* ]]
}

@test "Flatpak apps read the Noctalia colors" {
    install -D /etc/skel/.local/share/flatpak/overrides/global "${HOME}/.local/share/flatpak/overrides/global"

    run flatpak override --user --show

    [[ "${output}" == *'xdg-config/gtk-3.0:ro'* && "${output}" == *'xdg-config/gtk-4.0:ro'* ]]
    [[ "${output}" == *'QT_QPA_PLATFORMTHEME=kde'* ]]
}
