#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "${TMP_DIR}"' EXIT

install -d "${TMP_DIR}/just"
cat > "${TMP_DIR}/just/60-custom.just" <<'EOF'
import? "60-dudley.just"
EOF
cat > "${TMP_DIR}/just/60-dudley.just" <<'EOF'
dudley:
    @echo dudley
EOF

cat > "${TMP_DIR}/just/update.just" <<'EOF'
update:
    @echo upstream-composefs
EOF

"${ROOT_DIR}/build/install-dakota-just.sh" \
    "${ROOT_DIR}/custom/ujust" \
    "${TMP_DIR}/just"

cat > "${TMP_DIR}/just/system.just" <<'EOF'
dx-group:
    @echo upstream-no-op
EOF
cat > "${TMP_DIR}/just/00-entry.just" <<'EOF'
set allow-duplicate-recipes
import "update.just"
import "system.just"
import "60-custom.just"
EOF

just --justfile "${TMP_DIR}/just/00-entry.just" --list > "${TMP_DIR}/just-list"
just --justfile "${TMP_DIR}/just/00-entry.just" --show update > "${TMP_DIR}/update-recipe"
grep -Fq upstream-composefs "${TMP_DIR}/update-recipe"
grep -Fq 'dudley' "${TMP_DIR}/just-list"
grep -Fq 'dudley-dakota' "${TMP_DIR}/just-list"
grep -Fq 'dudley-docker-group' "${TMP_DIR}/just-list"
test "$(just --justfile "${TMP_DIR}/just/00-entry.just" dx-group)" = 'upstream-no-op'
if grep -Fq 'configure-podman-docker' "${TMP_DIR}/just-list"; then
    echo 'FAIL: Dakota must not configure Podman as Docker' >&2
    exit 1
fi
grep -Fq 'install-default-apps' "${TMP_DIR}/just-list"

install -d "${TMP_DIR}/ujust-bin"
cat > "${TMP_DIR}/ujust-bin/ujust" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "${DUDLEY_UJUST_LOG}"
if [[ "$*" == 'bluefin-cli' ]]; then
    printf '%s\n' 'source /usr/share/ublue-os/bling/bling.sh' >> "${HOME}/.zshrc"
    printf '%s\n' '/usr/share/ublue-os/homebrew/cli.Brewfile' >> "${DUDLEY_BREW_LOG}"
fi
EOF
chmod +x "${TMP_DIR}/ujust-bin/ujust"
install -d "${TMP_DIR}/dakota-home"
printf '%s\n' '# Dakota user configuration' > "${TMP_DIR}/dakota-home/.zshrc"
DUDLEY_UJUST_LOG="${TMP_DIR}/ujust.log" \
DUDLEY_BREW_LOG="${TMP_DIR}/brew.log" \
HOME="${TMP_DIR}/dakota-home" \
PATH="${TMP_DIR}/ujust-bin:/usr/bin:/bin" \
    just --justfile "${TMP_DIR}/just/60-custom.just" dudley-dakota \
    > "${TMP_DIR}/dakota-output"
if grep -Fxq 'bluefin-cli' "${TMP_DIR}/ujust.log"; then
    echo 'FAIL: Dakota setup must not invoke Bluefin CLI or terminal bling' >&2
    exit 1
fi
test "$(cat "${TMP_DIR}/ujust.log")" = 'dudley'
test "$(cat "${TMP_DIR}/dakota-home/.zshrc")" = '# Dakota user configuration'
test ! -e "${TMP_DIR}/brew.log"
grep -Fq "ujust dudley-docker-group" "${TMP_DIR}/dakota-output"
if grep -Fq "ujust dx-group" "${TMP_DIR}/dakota-output"; then
    echo 'FAIL: Dakota setup must not recommend the upstream no-op dx-group recipe' >&2
    exit 1
fi

cat > "${TMP_DIR}/ujust-bin/gum" <<'EOF'
#!/usr/bin/env bash
exit "${DUDLEY_GUM_STATUS:-0}"
EOF
cat > "${TMP_DIR}/ujust-bin/sudo" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "${DUDLEY_SUDO_LOG}"
EOF
chmod +x "${TMP_DIR}/ujust-bin/gum" "${TMP_DIR}/ujust-bin/sudo"
DUDLEY_SUDO_LOG="${TMP_DIR}/sudo.log" \
PATH="${TMP_DIR}/ujust-bin:/usr/bin:/bin" \
    just --justfile "${TMP_DIR}/just/00-entry.just" dudley-docker-group
grep -Fxq "usermod -aG docker $(id -un)" "${TMP_DIR}/sudo.log"
rm "${TMP_DIR}/sudo.log"
DUDLEY_GUM_STATUS=1 \
DUDLEY_SUDO_LOG="${TMP_DIR}/sudo.log" \
PATH="${TMP_DIR}/ujust-bin:/usr/bin:/bin" \
    just --justfile "${TMP_DIR}/just/00-entry.just" dudley-docker-group
test ! -e "${TMP_DIR}/sudo.log"
DUDLEY_GUM_STATUS=130 \
DUDLEY_SUDO_LOG="${TMP_DIR}/sudo.log" \
PATH="${TMP_DIR}/ujust-bin:/usr/bin:/bin" \
    just --justfile "${TMP_DIR}/just/00-entry.just" dudley-docker-group
test ! -e "${TMP_DIR}/sudo.log"

DUDLEY_GUM_STATUS=42 \
DUDLEY_SUDO_LOG="${TMP_DIR}/sudo.log" \
PATH="${TMP_DIR}/ujust-bin:/usr/bin:/bin" \
    just --justfile "${TMP_DIR}/just/00-entry.just" dudley-docker-group \
    > "${TMP_DIR}/gum-failure-output" 2> "${TMP_DIR}/gum-failure-error" && {
        echo 'FAIL: a gum confirmation error must fail the recipe' >&2
        exit 1
    }
grep -Fq 'Docker group confirmation failed (gum exit 42).' "${TMP_DIR}/gum-failure-error"
test ! -e "${TMP_DIR}/sudo.log"

install -d "${TMP_DIR}/ujust-no-gum-bin"
ln -s "$(command -v just)" "${TMP_DIR}/ujust-no-gum-bin/just"
ln -s "$(command -v bash)" "${TMP_DIR}/ujust-no-gum-bin/bash"
ln -s "$(command -v env)" "${TMP_DIR}/ujust-no-gum-bin/env"
PATH="${TMP_DIR}/ujust-no-gum-bin" \
    just --justfile "${TMP_DIR}/just/00-entry.just" dudley-docker-group \
    > "${TMP_DIR}/gum-missing-output" 2> "${TMP_DIR}/gum-missing-error" && {
        echo 'FAIL: a missing gum command must fail the recipe' >&2
        exit 1
    }
grep -Fq 'gum is required to confirm Docker group enrollment.' "${TMP_DIR}/gum-missing-error"

for contract in \
    'install-default-apps|dudley' \
    'install-dev-tools|dudley' \
    'install-ide-tools|dudley' \
    'install-ai-tools|dudley ai' \
    'install-fonts|dudley' \
    'install-k8s-tools|dudley' \
    'install-all-brew|dudley' \
    'install-vscode|dudley'; do
    recipe="${contract%%|*}"
    expected="${contract#*|}"
    : > "${TMP_DIR}/ujust.log"
    DUDLEY_UJUST_LOG="${TMP_DIR}/ujust.log" \
    PATH="${TMP_DIR}/ujust-bin:/usr/bin:/bin" \
        just --justfile "${TMP_DIR}/just/60-custom.just" "${recipe}"
    test "$(cat "${TMP_DIR}/ujust.log")" = "${expected}"
done
if grep -Fq 'brew unlink podman' "${TMP_DIR}/just/60-custom.just"; then
    echo 'FAIL: Dakota must not mask Podman provenance with a Homebrew unlink workaround' >&2
    exit 1
fi

install -d \
    "${TMP_DIR}/docker-migration-home/.config/environment.d" \
    "${TMP_DIR}/docker-migration-bin"
printf 'DOCKER_HOST=unix:///run/user/1000/podman/podman.sock\n' > \
    "${TMP_DIR}/docker-migration-home/.config/environment.d/60-dudley-podman-docker.conf"
cat > "${TMP_DIR}/docker-migration-bin/systemctl" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "${DUDLEY_SYSTEMCTL_LOG}"
EOF
chmod +x "${TMP_DIR}/docker-migration-bin/systemctl"
HOME="${TMP_DIR}/docker-migration-home" \
DUDLEY_SYSTEMCTL_LOG="${TMP_DIR}/systemctl.log" \
PATH="${TMP_DIR}/docker-migration-bin:/usr/bin:/bin" \
    "${ROOT_DIR}/custom/dakota/usr/share/ublue-os/user-setup.hooks.d/18-dudley-docker-engine.sh"
test ! -e "${TMP_DIR}/docker-migration-home/.config/environment.d/60-dudley-podman-docker.conf"
grep -Fxq -- '--user daemon-reload' "${TMP_DIR}/systemctl.log"
grep -Fxq -- '--user unset-environment DOCKER_HOST' "${TMP_DIR}/systemctl.log"

install -d \
    "${TMP_DIR}/docker-source/usr/local/bin" \
    "${TMP_DIR}/docker-source/usr/local/libexec/docker/cli-plugins"
for command in containerd containerd-shim-runc-v2 ctr docker docker-init docker-proxy dockerd runc; do
    printf '#!/usr/bin/env bash\nprintf "%s-real-docker\\n"\n' "${command}" > \
        "${TMP_DIR}/docker-source/usr/local/bin/${command}"
    chmod +x "${TMP_DIR}/docker-source/usr/local/bin/${command}"
done
for plugin in docker-buildx docker-compose; do
    printf '#!/usr/bin/env bash\nprintf "%s-real-docker\\n"\n' "${plugin}" > \
        "${TMP_DIR}/docker-source/usr/local/libexec/docker/cli-plugins/${plugin}"
    chmod +x "${TMP_DIR}/docker-source/usr/local/libexec/docker/cli-plugins/${plugin}"
done

firewall_config="${TMP_DIR}/docker-root/usr/lib/python3.14/site-packages/firewall/config/__init__.py"
install -d "$(dirname "${firewall_config}")" "${TMP_DIR}/docker-root/usr/bin"
cat > "${firewall_config}" <<'EOF'
COMMANDS = {
    "ipv4": "/bin/false",
    "ipv4-restore": "/bin/false",
    "ipv6": "/bin/false",
    "ipv6-restore": "/bin/false",
    "eb": "/bin/false",
}
EOF
for command in iptables iptables-restore ip6tables ip6tables-restore; do
    install -m 0755 /usr/bin/true "${TMP_DIR}/docker-root/usr/bin/${command}"
done

"${ROOT_DIR}/build/install-dakota-docker.sh" \
    "${TMP_DIR}/docker-source" \
    "${TMP_DIR}/docker-root"

python3 - "${firewall_config}" <<'PY'
import runpy
import sys

commands = runpy.run_path(sys.argv[1])["COMMANDS"]
assert commands == {
    "ipv4": "/usr/bin/iptables",
    "ipv4-restore": "/usr/bin/iptables-restore",
    "ipv6": "/usr/bin/ip6tables",
    "ipv6-restore": "/usr/bin/ip6tables-restore",
    "eb": "/bin/false",
}, commands
PY

# Reinstallation preserves working upstream paths and unrelated backends.
sed -i 's|/usr/bin/iptables"|/usr/sbin/iptables"|' "${firewall_config}"
cp "${firewall_config}" "${TMP_DIR}/firewall-expected.py"
"${ROOT_DIR}/build/install-dakota-docker.sh" \
    "${TMP_DIR}/docker-source" "${TMP_DIR}/docker-root"
cmp "${firewall_config}" "${TMP_DIR}/firewall-expected.py"
chmod -x "${TMP_DIR}/docker-root/usr/bin/ip6tables-restore"
if "${ROOT_DIR}/build/install-dakota-docker.sh" \
    "${TMP_DIR}/docker-source" "${TMP_DIR}/docker-root"; then
    echo 'FAIL: Docker installation must reject a missing firewall helper' >&2
    exit 1
fi
chmod +x "${TMP_DIR}/docker-root/usr/bin/ip6tables-restore"

test "$("${TMP_DIR}/docker-root/usr/bin/docker")" = 'docker-real-docker'
test "$("${TMP_DIR}/docker-root/usr/bin/dockerd")" = 'dockerd-real-docker'
test "$("${TMP_DIR}/docker-root/usr/libexec/docker/cli-plugins/docker-compose")" = \
    'docker-compose-real-docker'
test -f "${TMP_DIR}/docker-root/usr/lib/systemd/system/docker.service"
test -f "${TMP_DIR}/docker-root/usr/lib/systemd/system/docker.socket"
test -f "${TMP_DIR}/docker-root/usr/lib/sysusers.d/dudley-docker.conf"
grep -Fq 'ExecStart=/usr/bin/dockerd' \
    "${TMP_DIR}/docker-root/usr/lib/systemd/system/docker.service"
grep -Fq 'SocketGroup=docker' \
    "${TMP_DIR}/docker-root/usr/lib/systemd/system/docker.socket"
grep -Fxq 'g docker - -' \
    "${TMP_DIR}/docker-root/usr/lib/sysusers.d/dudley-docker.conf"
test "$("${TMP_DIR}/docker-root/usr/bin/containerd")" = 'containerd-real-docker'

# Newer Docker images use embedded containerd and omit its standalone binary.
mv "${TMP_DIR}/docker-source/usr/local/bin/containerd" "${TMP_DIR}/containerd"
cp -a "${TMP_DIR}/docker-root" "${TMP_DIR}/docker-embedded-root"
rm "${TMP_DIR}/docker-embedded-root/usr/bin/containerd"
"${ROOT_DIR}/build/install-dakota-docker.sh" \
    "${TMP_DIR}/docker-source" "${TMP_DIR}/docker-embedded-root"
test ! -e "${TMP_DIR}/docker-embedded-root/usr/bin/containerd"
test "$("${TMP_DIR}/docker-embedded-root/usr/bin/dockerd")" = 'dockerd-real-docker'
test "$("${TMP_DIR}/docker-embedded-root/usr/bin/containerd-shim-runc-v2")" = \
    'containerd-shim-runc-v2-real-docker'

# Embedded containerd does not make the remaining Docker binaries optional.
for command in containerd-shim-runc-v2 ctr docker docker-init docker-proxy dockerd runc; do
    mv "${TMP_DIR}/docker-source/usr/local/bin/${command}" "${TMP_DIR}/${command}"
    if "${ROOT_DIR}/build/install-dakota-docker.sh" \
        "${TMP_DIR}/docker-source" "${TMP_DIR}/docker-embedded-root"; then
        echo "FAIL: Docker installation must reject missing ${command}" >&2
        exit 1
    fi
    mv "${TMP_DIR}/${command}" "${TMP_DIR}/docker-source/usr/local/bin/${command}"
done
mv "${TMP_DIR}/containerd" "${TMP_DIR}/docker-source/usr/local/bin/containerd"

test ! -e "${ROOT_DIR}/custom/dakota/usr/local/bin/docker"
test ! -e "${ROOT_DIR}/custom/dakota/usr/bin/dudley-podman-docker"
grep -Fq 'for command in bootc ujust podman' "${ROOT_DIR}/build/10-dakota.sh"

install -d "${TMP_DIR}/hooks-source" "${TMP_DIR}/hooks-destination"
for hook in \
    12-dudley-desktop-parity.sh \
    15-dudley-bazaar-launcher.sh \
    20-dudley-vscode-extensions.sh; do
    printf '#!/usr/bin/env bash\n' > "${TMP_DIR}/hooks-source/${hook}"
done
printf '#!/usr/bin/env bash\n' > "${TMP_DIR}/hooks-source/99-fedora-only.sh"
"${ROOT_DIR}/build/install-dakota-hooks.sh" \
    "${TMP_DIR}/hooks-source" \
    "${TMP_DIR}/hooks-destination"
test "$(find "${TMP_DIR}/hooks-destination" -type f | wc -l)" -eq 3
test ! -e "${TMP_DIR}/hooks-destination/99-fedora-only.sh"

install -d "${TMP_DIR}/dconf"
cp "${ROOT_DIR}/custom/dakota/etc/dconf/db/distro.d/99-dudley-terminal-keybindings" \
    "${TMP_DIR}/dconf/99-dudley-terminal-keybindings"
dconf compile "${TMP_DIR}/distro-db" "${TMP_DIR}/dconf"
if grep -Fq 'custom-keybindings=' "${TMP_DIR}/dconf/99-dudley-terminal-keybindings"; then
    echo 'FAIL: Dakota terminal keybinding override must not clobber inherited custom-keybindings' >&2
    exit 1
fi
grep -Fq "name='Terminal'" "${TMP_DIR}/dconf/99-dudley-terminal-keybindings"
grep -Fq "command='/usr/bin/ghostty --gtk-single-instance=true'" \
    "${TMP_DIR}/dconf/99-dudley-terminal-keybindings"
grep -Fq "binding='<Primary><Alt>t'" "${TMP_DIR}/dconf/99-dudley-terminal-keybindings"
if grep -Fq '/usr/bin/ptyxis --new-window' "${TMP_DIR}/dconf/99-dudley-terminal-keybindings"; then
    echo 'FAIL: Dakota terminal shortcut must not invoke Ptyxis' >&2
    exit 1
fi
jq -e '.launcher.hotkey == ""' \
    "${ROOT_DIR}/custom/dakota/etc/xdg/compass/compass.json" >/dev/null
grep -Fq 'copy_file /ctx/custom/dakota/etc/xdg/compass/compass.json' build/10-dakota.sh
grep -Fq '/etc/xdg/compass/compass.json' build/10-dakota.sh
grep -Fq 'install -D -m 0644 /usr/share/dudley/terminal/ghostty.conf /etc/ghostty/config' build/10-dakota.sh
grep -Fq 'cat /ctx/custom/dakota/etc/ghostty/config >> /etc/ghostty/config' build/10-dakota.sh
grep -Fq 'command = /home/linuxbrew/.linuxbrew/bin/zsh' custom/dakota/etc/ghostty/config
grep -Fq 'shell-integration = zsh' custom/dakota/etc/ghostty/config

install -d \
    "${TMP_DIR}/chrome-source/opt/google/chrome" \
    "${TMP_DIR}/chrome-source/usr/share/applications" \
    "${TMP_DIR}/chrome-source/usr/bin" \
    "${TMP_DIR}/chrome-root/usr/bin"
cat > "${TMP_DIR}/chrome-source/opt/google/chrome/google-chrome" <<'EOF'
#!/usr/bin/env bash
echo native-chrome
EOF
chmod +x "${TMP_DIR}/chrome-source/opt/google/chrome/google-chrome"
cat > "${TMP_DIR}/chrome-source/usr/share/applications/google-chrome.desktop" <<'EOF'
[Desktop Entry]
Exec=/usr/bin/google-chrome-stable %U
Icon=google-chrome
EOF
for size in 16 24 32 48 64 128 256; do
    printf 'chrome-icon-%s\n' "${size}" > \
        "${TMP_DIR}/chrome-source/opt/google/chrome/product_logo_${size}.png"
done
for command in xdg-desktop-menu xdg-icon-resource xdg-mime xdg-settings xdg-open xdg-email; do
    printf '%s\n' 'staged-copy' > \
        "${TMP_DIR}/chrome-source/usr/bin/${command}"
    chmod +x "${TMP_DIR}/chrome-source/usr/bin/${command}"
    printf '%s\n' "upstream-${command}" > "${TMP_DIR}/chrome-root/usr/bin/${command}"
done

install -d "${TMP_DIR}/chrome-bin"
cat > "${TMP_DIR}/chrome-bin/gtk-update-icon-cache" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" > "${DUDLEY_ICON_CACHE_LOG}"
EOF
chmod +x "${TMP_DIR}/chrome-bin/gtk-update-icon-cache"

PATH="${TMP_DIR}/chrome-bin:${PATH}" \
DUDLEY_ICON_CACHE_LOG="${TMP_DIR}/icon-cache.log" \
    "${ROOT_DIR}/build/install-dakota-chrome.sh" \
    "${TMP_DIR}/chrome-source" \
    "${TMP_DIR}/chrome-root"

test "$("${TMP_DIR}/chrome-root/usr/lib/opt/google/chrome/google-chrome")" = \
    'native-chrome'
test "$(readlink "${TMP_DIR}/chrome-root/usr/bin/google-chrome-stable")" = \
    '/opt/google/chrome/google-chrome'
test "$(readlink "${TMP_DIR}/chrome-root/var/opt/google")" = \
    '../../usr/lib/opt/google'
test -f "${TMP_DIR}/chrome-root/usr/share/applications/google-chrome.desktop"
for size in 16 24 32 48 64 128 256; do
    grep -Fxq "chrome-icon-${size}" \
        "${TMP_DIR}/chrome-root/usr/share/icons/hicolor/${size}x${size}/apps/google-chrome.png"
done
for command in xdg-desktop-menu xdg-icon-resource xdg-mime xdg-settings xdg-open xdg-email; do
    grep -Fxq "upstream-${command}" "${TMP_DIR}/chrome-root/usr/bin/${command}"
done
grep -Fxq -- \
    "-f -t ${TMP_DIR}/chrome-root/usr/share/icons/hicolor" \
    "${TMP_DIR}/icon-cache.log"
test ! -e "${ROOT_DIR}/custom/dakota/etc/flatpak/preinstall.d/dudley-dakota.preinstall"

if [[ ! -x build/10-dakota.sh ]]; then
    echo 'FAIL: Dakota assembly script must be executable in the build context' >&2
    exit 1
fi

grep -Eq '^ARG BASE_IMAGE_REF="ghcr\.io/projectbluefin/dakota:stable@sha256:[a-f0-9]{64}"$' Containerfile.dakota
if sed -n '/^FROM .* AS google-chrome$/,/^FROM .* AS review-runtime$/p' Containerfile.dakota \
    | grep -Eq 'xdg-utils|xdg-desktop-menu|xdg-icon-resource|xdg-mime|xdg-settings'; then
    echo 'FAIL: Chrome builder must not stage Fedora xdg utilities' >&2
    exit 1
fi
grep -Fq '/ctx/build/10-dakota.sh' Containerfile.dakota
grep -Fq 'RUN bootc container lint' Containerfile.dakota
grep -Fxq 'ARG VSCODE_REFRESH_TOKEN' Containerfile.dakota
grep -Fq '/contract/dudley-payload.v1.json /oci/dsb-common/contract/dudley-payload.v1.json' Containerfile.dakota
grep -Fq '/scripts/install-payload.py /oci/dsb-common/scripts/install-payload.py' Containerfile.dakota
grep -Fq '/ctx/oci/dsb-common/scripts/install-payload.py' build/10-dakota.sh
grep -Fq -- '--profile dakota' build/10-dakota.sh
grep -Fq -- '--contract /ctx/oci/dsb-common/contract/dudley-payload.v1.json' build/10-dakota.sh
grep -Fq -- '--dest /' build/10-dakota.sh
for required in \
    /etc/ublue-os/tags.json \
    /etc/umotd/config.json \
    /usr/libexec/dudley/ensure-homebrew \
    /usr/share/dudley/terminal-contract.json \
    /usr/share/dudley/terminal/ghostty.conf; do
    grep -Fq "    ${required}" build/10-dakota.sh
done
if grep -Fq '    /etc/profile.d/umotd.sh' build/10-dakota.sh; then
    echo "FAIL: Dakota must not reinstall Bluefin's umotd profile hook" >&2
    exit 1
fi
# shellcheck disable=SC2016
grep -Fq '[[ ! -e "${required}" ]]' build/10-dakota.sh
# shellcheck disable=SC2251
! grep -Eq '10-build\.sh|15-dx\.sh|rpm-ostree' Containerfile.dakota build/10-dakota.sh
final_stage="$(awk '$0 == "FROM ${BASE_IMAGE_REF}" { found=1 } found' Containerfile.dakota)"
if {
    printf '%s\n' "${final_stage}"
    sed -E '/^[[:space:]]*#/d; s/[[:space:]]+#.*$//' build/10-dakota.sh
} | grep -Eq '(^|[[:space:];|&/])(dnf|dnf5)([[:space:]]|$)'; then
    echo 'FAIL: the final Dakota image assembly must not invoke dnf or dnf5' >&2
    exit 1
fi
grep -Eq '^ARG CHROME_BUILDER_REF="registry\.fedoraproject\.org/fedora:46@sha256:[a-f0-9]{64}"$' Containerfile.dakota
grep -Fq 'rpmkeys --checksig /tmp/google-chrome.rpm' Containerfile.dakota
grep -Fq 'COPY --from=google-chrome /chrome-root /oci/google-chrome' Containerfile.dakota
grep -Fq 'CONTAINERFILE=./Containerfile.dakota' .github/workflows/build-dakota.yml
grep -Fq 'ghcr.io/projectbluefin/dakota:stable@sha256:' .github/workflows/build-dakota.yml
grep -Fq 'ghcr.io/projectbluefin/dakota-nvidia:stable@sha256:' .github/workflows/build-dakota.yml
grep -Fq 'projectbluefin/actions/bootc-build/sign-and-publish@' .github/workflows/build-dakota.yml
# shellcheck disable=SC2016
grep -Fq 'type=raw,value=${{ matrix.tag }}' .github/workflows/build-dakota.yml
grep -Fq 'type=sha' .github/workflows/build-dakota.yml

python3 - <<'PY'
import json
import re
from pathlib import Path

import yaml

workflow = yaml.safe_load(Path('.github/workflows/build-dakota.yml').read_text())
variants = workflow['jobs']['build_push_dakota']['strategy']['matrix']['include']
assert {(item['tag'], item['base_image_ref'].split('@', 1)[0]) for item in variants} == {
    ('dakota', 'ghcr.io/projectbluefin/dakota:stable'),
    ('dakota-nvidia', 'ghcr.io/projectbluefin/dakota-nvidia:stable'),
}
assert not Path('iso/dakota.toml').exists(), (
    'Dakota live-media assembly belongs to joshyorko/dudley-iso'
)
cards_workflow = yaml.safe_load(Path('.github/workflows/validate-cards.yml').read_text())
cards_steps = cards_workflow['jobs']['validate']['steps']
assert cards_steps[0]['uses'] == 'actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1'
assert cards_steps[1]['uses'] == 'actions/setup-node@8fccf151e3ba8038c300f83b40c8fd1e94f9c5ce'
renovate = json.loads(Path('.github/renovate.json5').read_text())
assert any(
    any(re.search(pattern.strip('/'), 'Containerfile.dakota') for pattern in manager.get('managerFilePatterns', []))
    and any(
        'ARG BASE_IMAGE_REF=' in match
        and r'(?<depName>ghcr\.io\/projectbluefin\/dakota)' in match
        for match in manager.get('matchStrings', [])
    )
    for manager in renovate['customManagers']
)
assert any(
    any('build-dakota' in pattern for pattern in manager.get('managerFilePatterns', []))
    and any('dakota(?:-nvidia)?' in match for match in manager.get('matchStrings', []))
    for manager in renovate['customManagers']
), 'Renovate must pin both Dakota workflow base images'
PY

if just --list 2>&1 | grep -Fq 'build-dakota-iso'; then
    echo 'FAIL: Dakota ISO assembly belongs to joshyorko/dudley-iso' >&2
    exit 1
fi

echo 'PASS: Dakota variant assembly and publish contract is present'
