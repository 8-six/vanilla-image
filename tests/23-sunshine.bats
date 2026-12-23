#!/usr/bin/env bats
load helpers

@test "sunshine does not start unless the user enables it" {
    run ! is_enabled_for_users app-dev.lizardbyte.app.Sunshine.service
}

@test "sunshine finds its libraries" {
    run ! grep 'not found' <(ldd /usr/bin/sunshine)
}

@test "sunshine is installed with its capabilities" {
    is_installed sunshine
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

    # TCP and UDP, for tailscale0 with IPv4 and IPv6 and for three networks
    [[ "$(wc -l <<<"${rules}")" -eq 10 ]]
    run ! grep -vE -- '-i tailscale0 |-s (10\.0\.0\.0/8|172\.16\.0\.0/12|192\.168\.0\.0/16) ' <<<"${rules}"
}
