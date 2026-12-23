#!/usr/bin/env bats
load helpers

readonly LIBEXEC="/usr/libexec/vanilla-image/firstsetup"
readonly FIRST_SETUP_SCRIPTS="/usr/share/org.vanillaos.FirstSetup/vanilla_first_setup/scripts"

readonly KEYBOARD_FILES=(/etc/vconsole.conf /etc/xdg/umbriel/keyboard.toml /etc/xdg/fcitx5/profile)

setup() {
    tar -cf "${BATS_TEST_TMPDIR}/keyboard.tar" --ignore-failed-read -P "${KEYBOARD_FILES[@]}" 2>/dev/null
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

# The PAM files that greetd includes already load the module.
@test "greetd unlocks the keyring once" {
    local type

    for type in auth session; do
        [[ "$(pam_rules greetd "${type}" | grep -c 'pam_gnome_keyring.so')" -eq 1 ]]
    done
}

@test "keyboard saves a layout without a variant" {
    "${FIRST_SETUP_SCRIPTS}/keyboard" pc105 de

    grep -qx 'variant = ""' /etc/xdg/umbriel/keyboard.toml
    grep -qx 'Default Layout=de' /etc/xdg/fcitx5/profile
    grep -qx 'DefaultIM=keyboard-de' /etc/xdg/fcitx5/profile
}

@test "keyboard saves the layout for the console, Umbriel and Fcitx5" {
    "${FIRST_SETUP_SCRIPTS}/keyboard" pc105 br nodeadkeys

    grep -qx 'XKBLAYOUT=br' /etc/vconsole.conf
    grep -qx 'XKBVARIANT=nodeadkeys' /etc/vconsole.conf
    grep -qx 'layout = "br"' /etc/xdg/umbriel/keyboard.toml
    grep -qx 'variant = "nodeadkeys"' /etc/xdg/umbriel/keyboard.toml
    grep -qx 'Default Layout=br-nodeadkeys' /etc/xdg/fcitx5/profile
    grep -qx 'DefaultIM=keyboard-br-nodeadkeys' /etc/xdg/fcitx5/profile
    grep -qx 'Name=keyboard-br-nodeadkeys' /etc/xdg/fcitx5/profile
    HOME="${BATS_TEST_TMPDIR}" XDG_CONFIG_HOME="${BATS_TEST_TMPDIR}" umbriel config validate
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

@test "new users get the Umbriel, qt5ct and qt6ct configs" {
    grep -q '^\[keybinds\]' /etc/skel/.config/umbriel/config.toml
    grep -qx 'color_scheme_path=~/.config/qt5ct/colors/noctalia.conf' /etc/skel/.config/qt5ct/qt5ct.conf
    grep -qx 'color_scheme_path=~/.config/qt6ct/colors/noctalia.conf' /etc/skel/.config/qt6ct/qt6ct.conf
}

@test "the adw-gtk3 themes are installed" {
    [[ -f /usr/share/themes/adw-gtk3/gtk-3.0/gtk.css ]]
    [[ -f /usr/share/themes/adw-gtk3-dark/gtk-3.0/gtk.css ]]
}

@test "the desktop packages are installed" {
    local package

    for package in luciole noctalia noctalia-greeter umbriel xdg-desktop-portal-gtk xdg-desktop-portal-umbriel \
        xwayland fcitx5 qt5ct qt6ct kitty xdg-terminal-exec gnome-keyring; do
        is_installed "${package}"
    done
}

@test "the First Setup scripts are executable and parse" {
    local script

    for script in "${LIBEXEC}"/* "${FIRST_SETUP_SCRIPTS}"/keyboard \
        "${FIRST_SETUP_SCRIPTS}"/live-keyboard "${FIRST_SETUP_SCRIPTS}"/open-accessibility-settings \
        "${FIRST_SETUP_SCRIPTS}"/open-network-settings; do
        [[ -x "${script}" ]]
        sh -n "${script}"
    done

    # An upgrade of vanilla-first-setup would restore the GNOME versions.
    grep -q umbriel "${FIRST_SETUP_SCRIPTS}"/keyboard
    grep -q umbriel "${FIRST_SETUP_SCRIPTS}"/live-keyboard
    grep -q setsid "${FIRST_SETUP_SCRIPTS}"/open-accessibility-settings "${FIRST_SETUP_SCRIPTS}"/open-network-settings
}

@test "the Noctalia repository uses the installed key" {
    is_installed nickh-archive-keyring
    grep -qx 'Signed-By: /usr/share/keyrings/nickh-archive-keyring.gpg' /etc/apt/sources.list.d/noctalia.sources
    [[ -s /usr/share/keyrings/nickh-archive-keyring.gpg ]]
}

# Qt 5 and Qt 6 share QT_QPA_PLATFORMTHEME.
@test "the qt6ct plugin answers to qt5ct" {
    grep -q 'QT_QPA_PLATFORMTHEME = "qt5ct"' /etc/xdg/umbriel/config.toml
    grep -aq 'qt6cteqt5ct' /usr/lib/x86_64-linux-gnu/qt6/plugins/platformthemes/libqt6ct.so
}

@test "the user units and drop-ins parse" {
    XDG_RUNTIME_DIR="${BATS_TEST_TMPDIR}" systemd-analyze --user --man=no verify \
        /usr/lib/systemd/user/noctalia.service /usr/lib/systemd/user/fcitx5.service

    run systemctl cat user@.service
    [[ "${output}" == *"LimitRTPRIO=1"* ]]

    run systemctl cat bluetooth.service
    [[ "${output}" == *"ConditionPathIsDirectory="* ]]
}

@test "tmpfiles creates the greeter state directory" {
    rm -rf /var/lib/noctalia-greeter

    systemd-tmpfiles --create /usr/lib/tmpfiles.d/noctalia-greeter.conf

    [[ "$(stat -c '%U:%G' /var/lib/noctalia-greeter)" == "_greetd:_greetd" ]]
}

@test "Umbriel accepts the config of new users" {
    HOME="${BATS_TEST_TMPDIR}" XDG_CONFIG_HOME=/etc/skel/.config umbriel config validate
}

@test "Umbriel and Noctalia accept the system configs" {
    HOME="${BATS_TEST_TMPDIR}" XDG_CONFIG_HOME="${BATS_TEST_TMPDIR}" umbriel config validate
    HOME="${BATS_TEST_TMPDIR}" XDG_CONFIG_HOME="${BATS_TEST_TMPDIR}" noctalia config validate
}

# config.toml overrides the files that it includes.
@test "Umbriel reads the keyboard layout that First Setup writes" {
    grep -q '"/etc/xdg/umbriel/keyboard.toml"' /etc/xdg/umbriel/config.toml
    run ! grep -q '^\[input.keyboard\]' /etc/xdg/umbriel/config.toml
}
