#!/usr/bin/env bats
load helpers

@test "/sysconf is a copy of /etc" {
    [[ -z "${SYSCONF_DIFF_AT_START}" ]]
}

@test "dpkg has no broken or half-removed packages" {
    [[ -z "$(dpkg --audit)" ]]
    [[ -z "$(dpkg -l | awk '/^rc/')" ]]
    apt-get check
}

@test "no unit link points to a missing unit" {
    [[ -z "$(find /etc/systemd -xtype l)" ]]
}

@test "the package scripts leave no old files" {
    [[ -z "$(find /etc -name '*.dpkg-*' -o -name '*.ucf-*' -o -name '*.old')" ]]
}

@test "the unused files of Vanilla OS are removed" {
    [[ ! -e /usr/systemd && ! -e /etc/iptables/rules.v4 && ! -e /usr/share/ikaros ]]
}

@test "sudo is removed" {
    run ! is_installed sudo
}

@test "the GSettings schemas compile" {
    glib-compile-schemas --dry-run --strict /usr/share/glib-2.0/schemas
}

@test "the image has no downloaded packages" {
    [[ -z "$(find /var/cache/apt/archives -name '*.deb')" ]]
}

@test "the image has no Go caches of the base image" {
    [[ ! -e /root/.cache/go-build && ! -e /root/go ]]
}

@test "the machine ID is empty, so the first boot does not enable every service" {
    [[ -f /etc/machine-id && ! -s /etc/machine-id && ! -e /var/lib/dbus/machine-id ]]
}
