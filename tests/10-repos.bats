#!/usr/bin/env bats
load helpers

@test "apt-get update works with every repository" {
    run apt-get update --error-on=any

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

@test "the Debian repository is a snapshot" {
    grep -qxE 'URIs: https://repo3\.vanillaos\.org/[0-9]{8}T[0-9]{6}Z' /etc/apt/sources.list.d/vanilla-base.sources
}

@test "the image has no downloaded packages" {
    [[ -z "$(find /var/cache/apt/archives -name '*.deb')" ]]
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

# A held package is not in the list of upgrades, so the test of the snapshot does not see an old kernel.
@test "the kernel packages are on hold and have the version of the snapshot" {
    local package

    for package in linux-image-amd64 linux-headers-amd64; do
        [[ "$(apt-mark showhold "${package}")" == "${package}" ]]
        [[ "$(installed_version "${package}")" == "$(candidate_version "${package}")" ]]
    done
}

@test "the Noctalia repository uses the installed key" {
    is_installed nickh-archive-keyring
    [[ -s /usr/share/keyrings/nickh-archive-keyring.gpg ]]
}
