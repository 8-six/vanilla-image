#!/usr/bin/env bats
load helpers

@test "the driver keeps the video memory across suspend" {
    modprobe --showconfig | grep -q '^options nvidia .*NVreg_PreserveVideoMemoryAllocations=1'
}

@test "the image has no DKMS signing key" {
    [[ ! -e /var/lib/dkms/mok.key ]]
}

@test "the kernel has the NVIDIA module of the driver" {
    local driver

    driver="$(installed_version nvidia-driver)"

    [[ "$(modinfo -k "$(kernel_version)" -F version nvidia)" == "${driver%%-*}" ]]
}

@test "the NVIDIA packages are installed and on hold" {
    local package

    for package in nvidia-container-toolkit nvidia-open; do
        is_installed "${package}"
        [[ "$(apt-mark showhold "${package}")" == "${package}" ]]
    done

    is_installed nvidia-vaapi-driver
}

@test "the PRIME tools are installed" {
    [[ -x /usr/bin/nrun && -x /usr/bin/prime-switch ]]
    [[ "$(prime-switch query)" == *on-demand* ]]
    is_installed switcheroo-control
    is_enabled switcheroo-control.service
}
