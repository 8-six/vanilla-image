#!/usr/bin/env bats
load helpers

readonly LIBEXEC="/usr/libexec/vanilla-image/firstsetup"

readonly KEYBOARD_FILES=(/etc/default/keyboard /etc/xdg/fcitx5/profile)

setup() {
    tar -cf "${BATS_TEST_TMPDIR}/keyboard.tar" --ignore-failed-read -P "${KEYBOARD_FILES[@]}" 2>/dev/null
}

system_keymap() {
    dbus-run-session -- sh -c '
        export DBUS_SYSTEM_BUS_ADDRESS="$DBUS_SESSION_BUS_ADDRESS"
        /usr/lib/systemd/systemd-localed >/dev/null 2>&1 &
        for _ in $(seq 50); do
            busctl --system status org.freedesktop.locale1 >/dev/null 2>&1 && break
            sleep 0.1
        done
        busctl --system get-property org.freedesktop.locale1 /org/freedesktop/locale1 org.freedesktop.locale1 \
            X11Layout X11Variant
        kill $!
    ' 3>&-
}

teardown() {
    rm -f "${KEYBOARD_FILES[@]}"
    tar -xf "${BATS_TEST_TMPDIR}/keyboard.tar" -P

    if id firstsetup-test >/dev/null 2>&1; then
        userdel firstsetup-test
    fi
}

@test "First Setup is skipped without a First Setup user" {
    run ! "${LIBEXEC}/greetd-config"
}

@test "greetd logs the First Setup user into the First Setup session" {
    groupadd -f vanilla-first-setup
    useradd -M -G vanilla-first-setup firstsetup-test

    "${LIBEXEC}/greetd-config"

    grep -qx 'user = "firstsetup-test"' /run/greetd-firstsetup.toml
    grep -qx "command = \"${LIBEXEC}/session\"" /run/greetd-firstsetup.toml
}

@test "greetd exits after the First Setup session, so the login screen starts" {
    [[ "$(sed -n '/^\[default_session\]/,/^$/p' "${LIBEXEC}/greetd-config")" == *'command = "true"'* ]]

    systemctl cat firstsetup.service | grep -qx 'Before=pollen-login.service'
    systemctl cat firstsetup.service | grep -qx 'Type=oneshot'
}

@test "First Setup and the login screen start at boot and fcitx5 starts with the session" {
    is_enabled firstsetup.service
    is_enabled pollen-login.service
    run ! is_enabled greetd.service
    [[ "$(readlink -f /etc/systemd/system/display-manager.service)" == "/usr/lib/systemd/system/pollen-login.service" ]]
    is_enabled_for_users fcitx5.service
}

@test "First Setup starts after its user is removed" {
    systemctl cat firstsetup.service | grep -qx 'After=remove-first-setup-user.service'
}

@test "the login screen unlocks the keyring once" {
    local type

    for type in auth session; do
        [[ "$(pam_rules pollen-login "${type}" | grep -c 'pam_gnome_keyring.so')" -eq 1 ]]
    done
}

@test "keyboard saves a layout without a variant" {
    "${FIRST_SETUP_SCRIPTS}/keyboard" pc105 de

    grep -qx 'XKBVARIANT=' /etc/vconsole.conf
    grep -qx 'Default Layout=de' /etc/xdg/fcitx5/profile
    grep -qx 'DefaultIM=keyboard-de' /etc/xdg/fcitx5/profile
}

@test "Umbriel gets US international from the system by default" {
    run --separate-stderr system_keymap

    [[ "${lines[0]}" == 's "us"' && "${lines[1]}" == 's "intl"' ]]
}

@test "keyboard saves the layout for the console, Umbriel and Fcitx5" {
    "${FIRST_SETUP_SCRIPTS}/keyboard" pc105 br nodeadkeys

    grep -qx 'XKBLAYOUT=br' /etc/vconsole.conf
    grep -qx 'XKBVARIANT=nodeadkeys' /etc/vconsole.conf
    grep -qx 'Default Layout=br-nodeadkeys' /etc/xdg/fcitx5/profile
    grep -qx 'DefaultIM=keyboard-br-nodeadkeys' /etc/xdg/fcitx5/profile
    grep -qx 'Name=keyboard-br-nodeadkeys' /etc/xdg/fcitx5/profile

    run --separate-stderr system_keymap
    [[ "${lines[0]}" == 's "br"' && "${lines[1]}" == 's "nodeadkeys"' ]]
}

@test "kitty is the default terminal" {
    HOME="${BATS_TEST_TMPDIR}" XDG_CURRENT_DESKTOP=pollen:umbriel run xdg-terminal-exec --print-id
    [[ "${output}" == "kitty.desktop" ]]

    [[ "$(readlink -f /usr/bin/x-terminal-emulator)" == "/usr/bin/kitty" ]]
}

@test "live-keyboard splits layout+variant" {
    mkdir -p "${BATS_TEST_TMPDIR}/bin"
    printf '#!/bin/sh\necho "$@"\n' >"${BATS_TEST_TMPDIR}/bin/umbriel"
    chmod +x "${BATS_TEST_TMPDIR}/bin/umbriel"

    PATH="${BATS_TEST_TMPDIR}/bin:${PATH}" run "${FIRST_SETUP_SCRIPTS}/live-keyboard" us+intl

    [[ "${lines[1]}" == 'config set input.keyboard.layout "us"' ]]
    [[ "${lines[2]}" == 'config set input.keyboard.variant "intl"' ]]
}

@test "Luciole opens folders and picks files" {
    HOME="${BATS_TEST_TMPDIR}" XDG_CURRENT_DESKTOP=pollen:umbriel run xdg-mime query default inode/directory
    [[ "${output}" == "dev.noctalia.luciole.desktop" ]]

    HOME="${BATS_TEST_TMPDIR}" XDG_CURRENT_DESKTOP=pollen:umbriel run gio mime inode/directory
    [[ "${lines[0]}" == *"dev.noctalia.luciole.desktop" ]]

    grep -qx 'org.freedesktop.impl.portal.FileChooser=luciole;gtk' /etc/xdg-desktop-portal/pollen-portals.conf
}

@test "the First Setup scripts are executable and parse" {
    local script

    for script in "${LIBEXEC}"/* "${FIRST_SETUP_SCRIPTS}"/keyboard \
        "${FIRST_SETUP_SCRIPTS}"/live-keyboard \
        "${FIRST_SETUP_SCRIPTS}"/open-network-settings; do
        [[ -x "${script}" ]]
        sh -n "${script}"
    done

    grep -q umbriel "${FIRST_SETUP_SCRIPTS}"/live-keyboard
    grep -q setsid "${FIRST_SETUP_SCRIPTS}"/open-network-settings
}

@test "the user units and drop-ins parse" {
    verify_user_units umbriel@pollen.service pollen-desktop.service pollen-polkit.service fcitx5.service
    systemd-analyze --man=no verify firstsetup.service pollen-login.service

    run systemctl cat user@.service
    [[ "${output}" == *"LimitRTPRIO=1"* ]]

    run systemctl cat bluetooth.service
    [[ "${output}" == *"ConditionPathIsDirectory="* ]]
}

@test "the login screen can use its home after its user ID changes" {
    rm -rf /var/lib/pollen-greeter
    systemd-tmpfiles --create pollen-greeter.conf vanilla-image-pollen-greeter.conf
    [[ "$(stat -c '%U:%G %a' /var/lib/pollen-greeter)" == "pollen-greeter:pollen-greeter 700" ]]

    chown 12345:12345 /var/lib/pollen-greeter
    systemd-tmpfiles --create pollen-greeter.conf vanilla-image-pollen-greeter.conf
    [[ "$(stat -c '%U:%G %a' /var/lib/pollen-greeter)" == "pollen-greeter:pollen-greeter 700" ]]
}

@test "pollen-login accepts its PAM policies and its account" {
    local policy

    for policy in pollen-login pollen-login-greeter; do
        [[ "$(stat -c '%F %U:%G %a' "/etc/pam.d/${policy}")" == "regular file root:root 644" ]]
    done

    [[ "$(getent passwd pollen-greeter | cut -d: -f6)" == /var/lib/pollen-greeter ]]
}

@test "every program of Pollen finds its libraries" {
    local program

    for program in /usr/bin/{luciole,pollen-calc,pollen-desktop,pollen-greeter,pollen-login,pollen-settings,umbriel} \
        /usr/libexec/xdg-desktop-portal-umbriel; do
        [[ -x "${program}" ]]
        run ! grep 'not found' <(ldd "${program}")
    done
}

@test "Pollen does not theme other apps" {
    HOME="${BATS_TEST_TMPDIR}" XDG_CONFIG_HOME="${BATS_TEST_TMPDIR}" run pollen-desktop config export

    [[ "${output}" == *'builtin_ids = []'* && "${output}" == *'community_ids = []'* ]]
}

@test "fcitx5 writes ç with the dead acute in English" {
    local generator=/usr/lib/systemd/user-environment-generators/30-systemd-environment-d-generator
    local xcompose

    xcompose="$("${generator}" | sed -n 's/^XCOMPOSEFILE=//p')"
    HOME="${BATS_TEST_TMPDIR}" XDG_RUNTIME_DIR="${BATS_TEST_TMPDIR}" LC_ALL=en_US.UTF-8 XCOMPOSEFILE="${xcompose}" \
        run --separate-stderr dbus-run-session -- python3 "${BATS_TEST_DIRNAME}/compose.py" 3>&-

    [[ "${output}" == "çÇ" ]]
}

@test "Umbriel accepts its default config" {
    HOME="${BATS_TEST_TMPDIR}" XDG_CONFIG_HOME="${BATS_TEST_TMPDIR}" umbriel config validate
}

@test "the GTK theme that Pollen can color is installed" {
    [[ -d /usr/share/themes/adw-gtk3 && -d /usr/share/themes/adw-gtk3-dark ]]
}

@test "nothing overrides the Qt theme that Pollen sets" {
    run /usr/lib/systemd/user-environment-generators/30-systemd-environment-d-generator
    [[ "${output}" != *QT_QPA_PLATFORMTHEME* ]]
    [[ ! -e /etc/xdg/kdeglobals ]]
}

@test "each user gets the theming permissions of Flatpak apps" {
    local home="${BATS_TEST_TMPDIR}/home"

    is_enabled_for_users systemd-tmpfiles-setup.service

    mkdir "${home}"
    HOME="${home}" XDG_RUNTIME_DIR="${BATS_TEST_TMPDIR}" \
        systemd-tmpfiles --user --create /usr/share/user-tmpfiles.d/vanilla-image-theming.conf

    HOME="${home}" XDG_DATA_HOME="${home}/.local/share" run flatpak override --user --show
    [[ "${output}" == *"xdg-config/gtk-4.0:ro"* && "${output}" == *"QT_QPA_PLATFORMTHEME=kde"* ]]
}
