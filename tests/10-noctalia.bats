#!/usr/bin/env bats
load helpers

readonly TEMPLATES="/usr/share/noctalia/assets/templates"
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

@test "greetd keeps the greeter config without a First Setup user" {
    "${LIBEXEC}/greetd-config"

    cmp /etc/greetd/noctalia-greeter.toml /run/greetd-firstsetup.toml
}

@test "greetd logs the First Setup user into the First Setup session" {
    groupadd -f vanilla-first-setup
    useradd -M -G vanilla-first-setup firstsetup-test

    "${LIBEXEC}/greetd-config"

    grep -qx 'user = "firstsetup-test"' /run/greetd-firstsetup.toml
    grep -qx "command = \"${LIBEXEC}/session\"" /run/greetd-firstsetup.toml
}

@test "greetd starts at boot and Noctalia and fcitx5 start with the session" {
    is_enabled greetd.service
    is_enabled_for_users noctalia.service
    is_enabled_for_users fcitx5.service
}

@test "greetd starts with the First Setup config, after the First Setup user is removed" {
    local unit

    unit="$(systemctl cat greetd.service)"

    [[ "$(grep '^ExecStart=' <<<"${unit}" | tail -n 1)" == "ExecStart=greetd --config /run/greetd-firstsetup.toml" ]]
    grep -qx 'After=remove-first-setup-user.service' <<<"${unit}"
}

@test "greetd unlocks the keyring once" {
    local type

    for type in auth session; do
        [[ "$(pam_rules greetd "${type}" | grep -c 'pam_gnome_keyring.so')" -eq 1 ]]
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
    HOME="${BATS_TEST_TMPDIR}" XDG_CURRENT_DESKTOP=Umbriel run xdg-terminal-exec --print-id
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
    HOME="${BATS_TEST_TMPDIR}" XDG_CURRENT_DESKTOP=Umbriel run xdg-mime query default inode/directory
    [[ "${output}" == "dev.noctalia.luciole.desktop" ]]

    HOME="${BATS_TEST_TMPDIR}" XDG_CURRENT_DESKTOP=Umbriel run gio mime inode/directory
    [[ "${lines[0]}" == *"dev.noctalia.luciole.desktop" ]]

    grep -qx 'org.freedesktop.impl.portal.FileChooser=luciole;gtk' /etc/xdg-desktop-portal/umbriel-portals.conf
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
    verify_user_units noctalia.service fcitx5.service

    run systemctl cat user@.service
    [[ "${output}" == *"LimitRTPRIO=1"* ]]

    run systemctl cat bluetooth.service
    [[ "${output}" == *"ConditionPathIsDirectory="* ]]
}

@test "tmpfiles creates the greeter state directory with the config" {
    rm -rf /var/lib/noctalia-greeter

    systemd-tmpfiles --create /usr/lib/tmpfiles.d/noctalia-greeter.conf

    [[ "$(stat -c '%U:%G' /var/lib/noctalia-greeter)" == "_greetd:_greetd" ]]
    setpriv --reuid=_greetd --clear-groups grep -q refresh_rate /var/lib/noctalia-greeter/greeter.toml
}

@test "Noctalia does not theme other apps" {
    HOME="${BATS_TEST_TMPDIR}" XDG_CONFIG_HOME="${BATS_TEST_TMPDIR}" run noctalia config export full

    [[ "${output}" == *'builtin_ids = []'* && "${output}" == *'community_ids = []'* ]]
}

@test "Noctalia starts each app as its own service, also with a user config" {
    mkdir "${BATS_TEST_TMPDIR}/noctalia"
    printf '[shell]\npolkit_agent = true\n' >"${BATS_TEST_TMPDIR}/noctalia/config.toml"

    HOME="${BATS_TEST_TMPDIR}" XDG_CONFIG_HOME="${BATS_TEST_TMPDIR}" run noctalia config export full

    [[ "${output}" == *'launch_apps_as_systemd_services = true'* && "${output}" == *'polkit_agent = true'* ]]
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

@test "the GTK template of Noctalia finds its theme" {
    local config="${BATS_TEST_TMPDIR}/.config"
    local mode

    mkdir -p "${config}/gtk-3.0" "${config}/gtk-4.0"
    touch "${config}/gtk-3.0/noctalia.css" "${config}/gtk-4.0/noctalia.css"

    for mode in light dark; do
        HOME="${BATS_TEST_TMPDIR}" XDG_CONFIG_HOME="${config}" run dbus-run-session -- \
            sh -c "bash ${TEMPLATES}/gtk/apply.sh ${mode} && gsettings get org.gnome.desktop.interface gtk-theme" 3>&-
        [[ "${mode}" == light && "${output}" == *"'adw-gtk3'"* ||
            "${mode}" == dark && "${output}" == *"'adw-gtk3-dark'"* ]]
    done
}

@test "Qt apps use the colors that Noctalia writes" {
    local generator=/usr/lib/systemd/user-environment-generators/30-systemd-environment-d-generator
    local version

    "${generator}" | grep -qx 'QT_QPA_PLATFORMTHEME=qt6ct'

    for version in 5 6; do
        [[ -f "/usr/lib/x86_64-linux-gnu/qt${version}/plugins/platformthemes/libqt${version}ct.so" ]]
        grep -qxF "color_scheme_path=\$HOME/.config/qt${version}ct/colors/noctalia.conf" \
            "/etc/xdg/qt${version}ct/qt${version}ct.conf"
        grep -qF "\$XDG_CONFIG_HOME/qt${version}ct/colors/noctalia.conf" "${TEMPLATES}/builtin.toml"
    done
}

@test "KDE apps use the color scheme that Noctalia writes" {
    grep -qx 'ColorScheme=noctalia' /etc/xdg/kdeglobals
    grep -qF "\$XDG_DATA_HOME/color-schemes/noctalia.colors" "${TEMPLATES}/builtin.toml"
}

@test "each user gets the theming files that Flatpak and the containers read" {
    local home="${BATS_TEST_TMPDIR}/home"

    is_enabled_for_users systemd-tmpfiles-setup.service

    mkdir -p "${home}/.config"
    echo custom >"${home}/.config/kdeglobals"
    HOME="${home}" XDG_RUNTIME_DIR="${BATS_TEST_TMPDIR}" \
        systemd-tmpfiles --user --create /usr/share/user-tmpfiles.d/vanilla-image-theming.conf

    [[ "$(<"${home}/.config/kdeglobals")" == custom ]]
    cmp /etc/xdg/qt6ct/qt6ct.conf "${home}/.config/qt6ct/qt6ct.conf"
    cmp /etc/xdg/qt5ct/qt5ct.conf "${home}/.config/qt5ct/qt5ct.conf"

    HOME="${home}" XDG_DATA_HOME="${home}/.local/share" run flatpak override --user --show
    [[ "${output}" == *"xdg-config/gtk-4.0:ro"* && "${output}" == *"QT_QPA_PLATFORMTHEME=kde"* ]]
}
