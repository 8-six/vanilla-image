#!/usr/bin/env bats
load helpers

@test "anonymous connections cannot list shares" {
    [[ "$(testparm -s --parameter-name='restrict anonymous' 2>/dev/null)" == "2" ]]
}

@test "local.conf has only comments" {
    run ! grep -qv '^#' /etc/samba/local.conf
}

@test "nmbd does not start even when enabled" {
    run ! /usr/share/samba/is-configured nmb
}

@test "samba and cifs-utils are installed" {
    is_installed samba
    is_installed cifs-utils
    [[ -x /usr/sbin/mount.cifs ]]
}

@test "smb.conf parses" {
    testparm -s /etc/samba/smb.conf >/dev/null
}

@test "smbd and nmbd do not start at boot" {
    run ! is_enabled smbd.service
    run ! is_enabled nmbd.service
}

@test "tmpfiles creates the samba state directories" {
    rm -rf /var/lib/samba

    systemd-tmpfiles --create /usr/lib/tmpfiles.d/samba.conf

    [[ -d /var/lib/samba/private ]]
}

@test "ufw allows SMB only on tailscale0 and from private networks" {
    local rules

    rules="$(grep -hE '^-A .*--dport 445 ' /etc/ufw/user.rules /etc/ufw/user6.rules)"

    # tailscale0 with IPv4 and IPv6, and three networks
    [[ "$(wc -l <<<"${rules}")" -eq 5 ]]
    run ! grep -vE -- '-i tailscale0 |-s (10\.0\.0\.0/8|172\.16\.0\.0/12|192\.168\.0\.0/16) ' <<<"${rules}"
}
