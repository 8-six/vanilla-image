#!/usr/bin/env bats
load helpers

@test "1password is linked from /usr/lib/1Password" {
    [[ "$(readlink -f /usr/bin/1password)" == "/usr/lib/1Password/1password" ]]
    [[ -x /usr/lib/1Password/1password ]]
}

@test "tmpfiles recreates /opt/1Password" {
    rm -f /opt/1Password

    systemd-tmpfiles --create /usr/lib/tmpfiles.d/1password.conf

    [[ "$(readlink -f /opt/1Password)" == "/usr/lib/1Password" ]]
}

@test "the groups and the polkit owners exist" {
    getent group onepassword
    getent group onepassword-mcp
    grep -q 'unix-user:1000' /usr/share/polkit-1/actions/com.1password.1Password.policy
}

@test "the launcher lists 1Password" {
    desktop-file-validate /usr/share/applications/com.onepassword.OnePassword.desktop
}

@test "BrowserSupport keeps its setgid bit" {
    [[ -g /usr/lib/1Password/1Password-BrowserSupport ]]
}

@test "the app starts with the session, not from autostart" {
    is_enabled_for_users 1password.service
    [[ "$(readlink /etc/systemd/user/app-com.onepassword.OnePassword@autostart.service)" == "/dev/null" ]]
}
