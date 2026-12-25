#!/usr/bin/env bats
load helpers

@test "the gamemode group exists" {
    getent group gamemode
}

@test "games reach Discord at a socket that stays open for the session" {
    verify_user_units discord-ipc.socket discord-ipc@test.service
    is_enabled_for_users discord-ipc.socket
}

@test "the Discord socket skips a closed native Discord and reaches the Flatpak one" {
    local pid

    export XDG_RUNTIME_DIR="${BATS_TEST_TMPDIR}"
    mkdir -p "${XDG_RUNTIME_DIR}/app/com.discordapp.Discord"
    python3 -c 'import socket, sys; socket.socket(socket.AF_UNIX).bind(sys.argv[1])' "${XDG_RUNTIME_DIR}/discord-ipc-0"

    socat "UNIX-LISTEN:${XDG_RUNTIME_DIR}/app/com.discordapp.Discord/discord-ipc-0" \
        'SYSTEM:read -r line; echo "Discord got $line"' 3>&- &
    pid=$!
    timeout 5 sh -c 'until [ -S "$XDG_RUNTIME_DIR/app/com.discordapp.Discord/discord-ipc-0" ]; do sleep 0.1; done'

    run timeout 5 /usr/libexec/vanilla-image/discord-ipc <<<"handshake"
    kill "${pid}" 2>/dev/null || true

    [[ "${output}" == "Discord got handshake" ]]
}

@test "the kernel has ntsync" {
    modinfo -k "$(kernel_version)" ntsync >/dev/null
}
