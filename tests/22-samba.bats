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

@test "ufw allows SMB only on tailscale0" {
    grep -A1 'in_tailscale0' /etc/ufw/user.rules | grep -q -- '-i tailscale0 -p tcp --dport 445 -j ACCEPT'
    [[ "$(grep -c -- '--dport 445' /etc/ufw/user.rules /etc/ufw/user6.rules | awk -F: '{ n += $2 } END { print n }')" -eq 2 ]]
}
