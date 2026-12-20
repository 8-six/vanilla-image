#!/usr/bin/env bats
load helpers

@test "the Debian snapshot is newer than the base one and has what Noctalia needs" {
    run ! grep -q 'repo3.vanillaos.org/20261109T022520Z' /etc/apt/sources.list.d/vanilla-base.sources
    is_installed libjxl0.13
}

@test "the Noctalia repository uses the installed key" {
    is_installed nickh-archive-keyring
    [[ -s /usr/share/keyrings/nickh-archive-keyring.gpg ]]
}

@test "apt-get update works with every repository" {
    run apt-get update

    [[ "${status}" -eq 0 ]]
    [[ "${output}" != *$'\nW: '* ]]
    [[ "${output}" != *$'\nE: '* ]]
}

# The Noctalia and NVIDIA CUDA repositories have no snapshot, so only the Debian one is checked.
@test "every package is at the version of the pinned snapshot" {
    run apt-get -s -o Dir::Etc::SourceList=/etc/apt/sources.list.d/vanilla-base.sources \
        -o Dir::Etc::SourceParts=/nonexistent full-upgrade

    [[ "${output}" == *"0 upgraded, 0 newly installed, 0 to remove"* ]]
}

@test "the image has one kernel, the one that ABRoot boots, with the NVIDIA module of the driver" {
    local kernels=(/usr/lib/modules/*)
    local version="${kernels[0]##*/}"
    local driver

    [[ "${#kernels[@]}" -eq 1 ]]
    [[ -f "/boot/vmlinuz-${version}" && -f "/boot/initrd.img-${version}" ]]
    [[ "$(find /boot -maxdepth 1 -name 'vmlinuz-*' | wc -l)" -eq 1 ]]

    driver="$(dpkg-query -W -f='${Version}' nvidia-driver)"
    [[ "$(modinfo -k "${version}" -F version nvidia)" == "${driver%%-*}" ]]
}
