#!/usr/bin/env bats
load helpers

setup() {
    cp -p /etc/1password/custom_allowed_browsers "${BATS_TEST_TMPDIR}/allowed"
}

teardown() {
    cp -p "${BATS_TEST_TMPDIR}/allowed" /etc/1password/custom_allowed_browsers
}

fake_commands() {
    export CALLS="${BATS_TEST_TMPDIR}/calls"
    export HOME="${BATS_TEST_TMPDIR}"
    unset XDG_STATE_HOME

    mkdir "${BATS_TEST_TMPDIR}/bin"
    PATH="${BATS_TEST_TMPDIR}/bin:${PATH}"

    printf '#!/bin/sh\necho "$@" >>"$CALLS"\n' >"${BATS_TEST_TMPDIR}/bin/flatpak"
    printf '#!/bin/sh\nexec "$@"\n' >"${BATS_TEST_TMPDIR}/bin/pkexec"
    chmod +x "${BATS_TEST_TMPDIR}"/bin/*
}

@test "1password is linked from /usr/lib/1Password" {
    [[ "$(readlink -f /usr/bin/1password)" == "/usr/lib/1Password/1password" ]]
    [[ -x /usr/lib/1Password/1password ]]
}

@test "BrowserSupport keeps its setgid bit" {
    [[ -g /usr/lib/1Password/1Password-BrowserSupport ]]
}

@test "the app starts with the session, not from autostart" {
    verify_user_units 1password.service
    is_enabled_for_users 1password.service
    [[ "$(readlink /etc/systemd/user/app-com.onepassword.OnePassword@autostart.service)" == "/dev/null" ]]
}

@test "the groups and the polkit owners exist" {
    getent group onepassword
    getent group onepassword-mcp
    grep -q 'unix-user:1000' /usr/share/polkit-1/actions/com.1password.1Password.policy
}

@test "the launcher lists 1Password" {
    desktop-file-validate /usr/share/applications/com.onepassword.OnePassword.desktop
}

@test "tmpfiles recreates /opt/1Password" {
    rm -f /opt/1Password

    systemd-tmpfiles --create /usr/lib/tmpfiles.d/1password.conf

    [[ "$(readlink -f /opt/1Password)" == "/usr/lib/1Password" ]]
}

@test "1Password accepts no extra browser by default" {
    run ! grep -vE '^(#|$)' /etc/1password/custom_allowed_browsers
    [[ "$(stat -c '%U %a' /etc/1password/custom_allowed_browsers)" == "root 644" ]]
}

@test "Chrome, Chromium and Firefox find BrowserSupport" {
    local extension
    local file

    for file in /etc/chromium /etc/opt/chrome /usr/lib/mozilla; do
        file+=/native-messaging-hosts/com.1password.1password.json
        [[ -x "$(jq -r .path "${file}")" ]]

        for extension in $(jq -r '(.allowed_origins // .allowed_extensions)[]' "${file}"); do
            grep -qaF "${extension}" /usr/lib/1Password/1Password-BrowserSupport
        done
    done
}

@test "1password-flatpak connects and disconnects a Firefox browser" {
    fake_commands

    1password-flatpak enable --yes org.mozilla.firefox
    grep -qx 'override --user --talk-name=org.freedesktop.NativeMessagingProxy org.mozilla.firefox' "${CALLS}"
    grep -qx xdg-native-messaging-proxy /etc/1password/custom_allowed_browsers
    run ! grep -q flatpak-session-helper /etc/1password/custom_allowed_browsers
    [[ "$(1password-flatpak list)" == "org.mozilla.firefox (firefox)" ]]

    1password-flatpak disable org.mozilla.firefox
    grep -qx 'override --user --no-talk-name=org.freedesktop.NativeMessagingProxy org.mozilla.firefox' "${CALLS}"
    run ! grep -q xdg-native-messaging-proxy /etc/1password/custom_allowed_browsers
    [[ -z "$(1password-flatpak list)" ]]
}

@test "1password-flatpak connects and disconnects Chromium browsers" {
    local brave="${BATS_TEST_TMPDIR}/.var/app/com.brave.Browser"
    local manifest="${brave}/config/BraveSoftware/Brave-Browser/NativeMessagingHosts/com.1password.1password.json"

    fake_commands

    1password-flatpak enable --yes com.brave.Browser
    1password-flatpak enable --yes com.google.Chrome
    [[ "$(jq -r .path "${manifest}")" == "${brave}/data/1password-browser-support" ]]
    [[ -x "${brave}/data/1password-browser-support" ]]
    [[ "$(grep -cx flatpak-session-helper /etc/1password/custom_allowed_browsers)" -eq 1 ]]
    [[ "$(stat -c '%U %a' /etc/1password/custom_allowed_browsers)" == "root 644" ]]

    1password-flatpak disable com.brave.Browser
    [[ ! -e "${manifest}" && ! -e "${brave}/data/1password-browser-support" ]]
    grep -qx flatpak-session-helper /etc/1password/custom_allowed_browsers

    1password-flatpak disable com.google.Chrome
    run ! grep -q flatpak-session-helper /etc/1password/custom_allowed_browsers
}

@test "1password-flatpak changes nothing without a confirmation or with a wrong app" {
    fake_commands

    run ! 1password-flatpak enable com.google.Chrome </dev/null
    run ! 1password-flatpak enable --yes ../../etc
    run ! 1password-flatpak enable --yes org.example.Unknown
    run ! 1password-flatpak disable com.google.Chrome

    run ! grep -q override "${CALLS}"
    run ! grep -q flatpak-session-helper /etc/1password/custom_allowed_browsers
}

@test "the proxy for Flatpak browsers finds the manifest" {
    HOME="${BATS_TEST_TMPDIR}" run dbus-run-session -- gdbus call --session \
        --dest org.freedesktop.NativeMessagingProxy --object-path /org/freedesktop/nativemessagingproxy \
        --method org.freedesktop.NativeMessagingProxy.GetManifest com.1password.1password mozilla '{}'

    [[ "${output}" == *1Password-BrowserSupport* ]]
}

@test "the app accepts the CLI by its group and setgid bit" {
    [[ "$(stat -c '%U:%G %a' /usr/bin/op)" == "root:onepassword-cli 2755" ]]
    [[ "$(getent group onepassword-cli)" == "onepassword-cli:x:31002:" ]]
}
