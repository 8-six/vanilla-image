#!/usr/bin/env bats
load helpers

@test "sunshine does not start unless the user enables it" {
    run ! is_enabled_for_users app-dev.lizardbyte.app.Sunshine.service
}

@test "sunshine finds its libraries" {
    run ! grep 'not found' <(ldd /usr/bin/sunshine)
}

@test "sunshine keeps its capabilities" {
    [[ "$(getcap /usr/bin/sunshine)" == "/usr/bin/sunshine cap_sys_admin,cap_sys_nice=p" ]]
}

@test "the service adds the default config only when the user has none" {
    local command
    local config="${BATS_TEST_TMPDIR}/sunshine.conf"

    command="$(sed -n "s/^ExecStartPre=.* -c '\(.*\)' %E.*/\1/p" \
        /usr/lib/systemd/user/app-dev.lizardbyte.app.Sunshine.service.d/10-default-config.conf)"

    touch "${config}"
    sh -c "${command}" "${config}"
    grep -qx 'capture = wlr' "${config}"

    echo 'capture = kms' >"${config}"
    sh -c "${command}" "${config}"
    [[ "$(<"${config}")" == "capture = kms" ]]
}

@test "the web UI uses HTTPS and asks for a password" {
    local config="${BATS_TEST_TMPDIR}/sunshine/sunshine.conf"
    local pid
    local status

    mkdir "${BATS_TEST_TMPDIR}/sunshine"
    export HOME="${BATS_TEST_TMPDIR}" XDG_CONFIG_HOME="${BATS_TEST_TMPDIR}"
    cp /usr/share/vanilla-image/sunshine.conf "${config}"
    sunshine "${config}" --creds user password

    sunshine "${config}" >/dev/null 2>&1 3>&- &
    pid=$!
    status="$(curl -sk --retry 20 --retry-delay 1 --retry-connrefused -o /dev/null -w '%{http_code}' https://localhost:47990/)"
    kill "${pid}"

    [[ "${status}" == "401" ]]
}

@test "ufw allows Sunshine only on tailscale0 and from private networks" {
    local rules

    rules="$(grep -hE '^-A .*(47984|47998)' /etc/ufw/user.rules /etc/ufw/user6.rules)"

    [[ "$(wc -l <<<"${rules}")" -eq 10 ]]
    run ! grep -vE -- '-i tailscale0 |-s (10\.0\.0\.0/8|172\.16\.0\.0/12|192\.168\.0\.0/16) ' <<<"${rules}"
}

@test "ufw keeps the web UI closed to other machines" {
    run ! grep -hE '^-A .*47990' /etc/ufw/user.rules /etc/ufw/user6.rules
}

fake_umbriel() {
    mkdir "${BATS_TEST_TMPDIR}/bin"
    cat >"${BATS_TEST_TMPDIR}/bin/umbriel" <<'FAKE'
#!/bin/sh
case "$*" in
'windows --json')
    if [ -e "$BATS_TEST_TMPDIR/moved" ]; then
        echo '[]'
    else
        echo '[{"id":7,"workspace":"sunshine:1"},{"id":8,"workspace":"DP-1:1"}]'
    fi
    ;;
'workspaces --json')
    echo '[{"name":"1","output":"sunshine","active":true,"focused":true},
        {"name":"2","output":"DP-1","active":true,"focused":false}]'
    ;;
*)
    echo "$*" >>"$BATS_TEST_TMPDIR/calls"
    [ "$*" != "msg window-focus $CLOSED_WINDOW" ] || exit 1
    case "$*" in *move-to-workspace*) touch "$BATS_TEST_TMPDIR/moved" ;; esac
    ;;
esac
FAKE
    chmod +x "${BATS_TEST_TMPDIR}/bin/umbriel"
    export PATH="${BATS_TEST_TMPDIR}/bin:${PATH}"
    export XDG_RUNTIME_DIR="${BATS_TEST_TMPDIR}"
}

@test "a stream creates a monitor with the mode of the client" {
    fake_umbriel

    SUNSHINE_CLIENT_WIDTH=2560 SUNSHINE_CLIENT_HEIGHT=1600 SUNSHINE_CLIENT_FPS=90 \
        /usr/libexec/vanilla-image/umbriel-output create

    grep -qx 'output-create sunshine 2560x1600@90' "${BATS_TEST_TMPDIR}/calls"
}

@test "the end of a stream moves the windows and removes the monitor" {
    fake_umbriel

    /usr/libexec/vanilla-image/umbriel-output remove

    [[ "$(<"${BATS_TEST_TMPDIR}/calls")" == "msg window-focus 7
msg window-move-to-workspace-silent 2/DP-1
output-destroy sunshine
msg config-reload" ]]
}

@test "the end of a stream removes the monitor when a window closes too early" {
    fake_umbriel

    CLOSED_WINDOW=7 /usr/libexec/vanilla-image/umbriel-output remove

    grep -qx 'output-destroy sunshine' "${BATS_TEST_TMPDIR}/calls"
}

@test "Umbriel reads the focus rule of Steam only during a stream" {
    fake_umbriel
    export HOME="${BATS_TEST_TMPDIR}" XDG_CONFIG_HOME="${BATS_TEST_TMPDIR}"
    export POLLEN_CONFIG_HOME="${XDG_CONFIG_HOME}" UMBRIEL_DEFAULT_CONFIG=/usr/share/umbriel/config.toml

    mkdir "${BATS_TEST_TMPDIR}/umbriel"
    printf '[include]\nfiles = ["/usr/share/pollen-session/umbriel.toml"]\n\n[include.optional]\nfiles = ["$XDG_RUNTIME_DIR/umbriel-sunshine.toml"]\n' \
        >"${BATS_TEST_TMPDIR}/umbriel/config.toml"

    /usr/libexec/vanilla-image/umbriel-output create
    /usr/bin/umbriel config validate
    echo 'unknown = 1' >>"${XDG_RUNTIME_DIR}/umbriel-sunshine.toml"
    run ! /usr/bin/umbriel config validate

    /usr/libexec/vanilla-image/umbriel-output remove
    [[ ! -e "${XDG_RUNTIME_DIR}/umbriel-sunshine.toml" ]]
}
