# Dakota-native Dudley setup

[group('Apps')]
dudley-dakota:
    #!/usr/bin/env bash
    set -euo pipefail
    ujust dudley
    echo "Run 'ujust dudley-docker-group', then log out and back in, to enable non-root Docker access."

# Opt in to Docker group access, which grants root-equivalent privileges.
[group('System')]
dudley-docker-group:
    #!/usr/bin/env bash
    set -euo pipefail
    echo "Docker group membership grants root-equivalent access."
    if ! command -v gum >/dev/null 2>&1; then
        echo "gum is required to confirm Docker group enrollment." >&2
        exit 127
    fi
    if gum confirm "Add the current user to the Docker group?"; then
        :
    else
        gum_status=$?
        if [[ "${gum_status}" -eq 1 || "${gum_status}" -eq 130 ]]; then
            exit 0
        fi
        echo "Docker group confirmation failed (gum exit ${gum_status})." >&2
        exit "${gum_status}"
    fi
    sudo usermod -aG docker "$(id -un)"
    echo "Log out and back in to use Docker without sudo."
