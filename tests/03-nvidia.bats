#!/usr/bin/env bats
load helpers

@test "the driver keeps the video memory across suspend" {
    modprobe --showconfig | grep -q '^options nvidia .*NVreg_PreserveVideoMemoryAllocations=1'
}

@test "the image has no DKMS signing key" {
    [[ ! -e /var/lib/dkms/mok.key ]]
}

@test "the initrd of ABRoot starts the NVIDIA driver and has no nouveau" {
    local initrd

    initrd="/boot/initrd.img-$(kernel_version)"

    [[ -f "${initrd}" && ! -s "${initrd}" ]]
    update-initramfs -u

    lsinitramfs "${initrd}" | grep -q "lib/modules/$(kernel_version)/"
    lsinitramfs "${initrd}" | grep -q '/nvidia-drm\.ko'
    lsinitramfs "${initrd}" | grep -q '/firmware/nvidia/.*/gsp_.*\.bin'
    run ! grep -q '/nouveau\.ko' <(lsinitramfs "${initrd}")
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
}

@test "the PRIME tools are installed" {
    [[ -x /usr/bin/nrun && -x /usr/bin/prime-switch ]]
    [[ "$(prime-switch query)" == *on-demand* ]]
    is_installed switcheroo-control
    is_enabled switcheroo-control.service
}

@test "the session gets the NVIDIA shader cache settings" {
    run /usr/lib/systemd/user-environment-generators/30-systemd-environment-d-generator

    [[ "${output}" == *"__GL_SHADER_DISK_CACHE_SIZE=12000000000"* ]]
    [[ "${output}" == *"__GL_SHADER_DISK_CACHE_SKIP_CLEANUP=1"* ]]
}
