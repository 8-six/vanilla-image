#!/usr/bin/env bats
load helpers

@test "the image has one kernel" {
    local version

    version="$(kernel_version)"

    [[ "$(find /usr/lib/modules -mindepth 1 -maxdepth 1 | wc -l)" -eq 1 ]]
    [[ "$(find /boot -maxdepth 1 -name 'vmlinuz-*')" == "/boot/vmlinuz-${version}" ]]
}

@test "the initrd has the modules of the kernel" {
    lsinitramfs "/boot/initrd.img-$(kernel_version)" | grep -q "lib/modules/$(kernel_version)/"
}

# The snapshot test does not report held packages.
@test "the kernel packages are on hold and have the version of the snapshot" {
    local package

    for package in linux-headers-amd64 linux-image-amd64; do
        [[ "$(apt-mark showhold "${package}")" == "${package}" ]]
        [[ "$(installed_version "${package}")" == "$(candidate_version "${package}")" ]]
    done
}
