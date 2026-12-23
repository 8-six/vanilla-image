#!/usr/bin/env bats
load helpers

@test "dpkg has no broken or half-removed packages" {
    [[ -z "$(dpkg --audit)" ]]
    [[ -z "$(dpkg -l | awk '/^rc/')" ]]
    apt-get check
}

@test "no unit link points to a missing unit" {
    [[ -z "$(find /etc/systemd -xtype l)" ]]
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
