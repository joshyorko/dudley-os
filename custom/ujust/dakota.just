# Dakota-native Dudley setup

[group('Apps')]
dudley-dakota:
    #!/usr/bin/env bash
    set -euo pipefail
    ujust dudley
    echo "Run 'ujust dudley-docker-group', then log out and back in, to enable non-root Docker access."

[group('System')]
dudley-docker-group:
    #!/usr/bin/env bash
    set -euo pipefail
    echo "Docker group membership grants root-equivalent access."
    gum confirm "Add the current user to the Docker group?" || exit 0
    sudo /usr/sbin/usermod -aG docker "$(id -un)"
    echo "Log out and back in to use Docker without sudo."
