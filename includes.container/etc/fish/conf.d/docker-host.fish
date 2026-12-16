# fish does not read /etc/profile.d, and SSH sessions do not read environment.d.
if not set -q DOCKER_HOST; and set -q XDG_RUNTIME_DIR; and test (id -u) -ne 0
    set -gx DOCKER_HOST unix://$XDG_RUNTIME_DIR/podman/podman.sock
end
