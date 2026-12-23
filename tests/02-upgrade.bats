#!/usr/bin/env bats
load helpers

@test "the diverted files are the ones of Vanilla OS" {
    local file

    # The init of systemd does not mount /var and /etc.
    [[ ! -L /usr/sbin/init ]]
    grep -q '/usr/share/init.d' /usr/sbin/init
    grep -q '/usr/libexec/grub-mkconfig' /usr/sbin/grub-mkconfig
    grep -q '/etc/locales' /usr/sbin/locale-gen
    grep -q 'abroot' /usr/sbin/update-grub
    grep -q 'auth_admin_keep' /usr/share/polkit-1/actions/org.freedesktop.policykit.policy

    for file in /usr/sbin/{grub-mkconfig,init,locale-gen,update-grub}; do
        [[ -x "${file}" ]]
        [[ "$(dpkg-divert --listpackage "${file}")" == "LOCAL" ]]
    done
}

@test "the image has every kernel file that ABRoot moves" {
    local file

    for file in System.map config initrd.img vmlinuz; do
        [[ "$(find /boot -maxdepth 1 -name "${file}-*")" == "/boot/${file}-$(kernel_version)" ]]
    done

    [[ "$(cat /usr/share/vanilla/kernel-version)" == "$(kernel_version)" ]]
}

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

@test "the upgrade does not bring back what Vanilla OS changes" {
    [[ -z "$(find /usr/lib -name libgs_plugin_packagekit.so)" ]]
    grep -q 'vanilla-bgrt' /usr/share/initramfs-tools/hooks/plymouth
}
