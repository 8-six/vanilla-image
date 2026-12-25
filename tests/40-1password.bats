#!/usr/bin/env bats
load helpers

@test "1password is linked from /usr/lib/1Password" {
    [[ "$(readlink -f /usr/bin/1password)" == "/usr/lib/1Password/1password" ]]
    [[ -x /usr/lib/1Password/1password ]]
}

@test "BrowserSupport keeps its setgid bit" {
    [[ -g /usr/lib/1Password/1Password-BrowserSupport ]]
}

@test "the app starts with the session, not from autostart" {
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

@test "1Password accepts Helium and no other extra browser" {
    [[ "$(cat /etc/1password/custom_allowed_browsers)" == "helium" ]]
    [[ "$(stat -c '%U %a' /etc/1password/custom_allowed_browsers)" == "root 644" ]]
}

@test "Helium finds BrowserSupport" {
    [[ -x "$(jq -r .path /etc/chromium/native-messaging-hosts/com.1password.1password.json)" ]]
}

@test "the app accepts the CLI by its group and setgid bit" {
    [[ "$(stat -c '%U:%G %a' /usr/bin/op)" == "root:onepassword-cli 2755" ]]
    [[ "$(getent group onepassword-cli)" == "onepassword-cli:x:31002:" ]]
}

@test "bash and fish complete op" {
    bash -n /usr/share/bash-completion/completions/op
    fish --no-execute /usr/share/fish/vendor_completions.d/op.fish
    grep -q op /usr/share/bash-completion/completions/op
    grep -q op /usr/share/fish/vendor_completions.d/op.fish
}
