# Dudley Maintenance

This guide describes which repository owns each layer of the product image and
how the three published streams are built.

## Ownership boundaries

| Owner | Responsibility |
| --- | --- |
| Project Bluefin | Provides the Stable, Nvidia, and Dakota base images and the inherited platform behavior. |
| `dsb-common` | Owns reusable DSB and Dudley payloads: Brewfiles, Flatpak declarations, wallpapers, shared first-login hooks, the Chrome repository definition, and VS Code extension payloads. |
| `dudley-os` | Owns final product assembly: Containerfiles, copy order, image identity and metadata, baked packages such as Google Chrome, tests, workflows, and Dudley-only local glue. |

`dudleys-second-bedroom` is legacy source material only. Do not revive it for
new Dudley work; move reusable payload to `dsb-common` and retain only final
product assembly in `dudley-os`.

## Where changes belong

| Change | Repository |
| --- | --- |
| Reusable Brewfiles, Flatpak manifests, wallpapers, shared just recipes, Chrome repository definitions, VS Code extension payloads, or shared hooks | `dsb-common` |
| Final image layer order, build-time package installation, final metadata, image-specific tests, or local product glue | `dudley-os` |
| Base-image behavior and upstream platform changes | Project Bluefin |

The Stable and Nvidia product builds copy `dsb-common/shared`, then
`dsb-common/dudley`, then local `dudley-os` product files. Keep that order when
changing final assembly.

## Stream build inputs

| Stream | Workflow | Activation | Base and product input |
| --- | --- | --- | --- |
| Stable | `.github/workflows/build.yml` | Manual dispatch only while Bluefin builds are paused. | `Containerfile` on the Project Bluefin Stable base, with the pinned `dsb-common` OCI resource. |
| Nvidia | `.github/workflows/build-nvidia.yml` | Manual dispatch only while Bluefin builds are paused. | `Containerfile` with the workflow's pinned `NVIDIA_BASE_IMAGE_REF` for Project Bluefin Nvidia. |
| Dakota | `.github/workflows/build-dakota.yml` | Pull requests and default-branch pushes, plus manual dispatch. | `Containerfile.dakota` with pinned matrix inputs for matching `dakota` and `dakota-nvidia` file-only overlays. |

Dakota is experimental and does not carry Fedora RPM parity with the Stable and
Nvidia streams. Its product glue maps the Dudley contract to Dakota-native
components: Ghostty, native Podman, the real Docker Engine with Compose and
Buildx copied from a pinned upstream Docker image, signature-verified native
Chrome extracted in a disposable Fedora builder stage, and Homebrew-delivered
developer tools and VS Code Insiders. The Bluefin Review host runtime follows
the same builder-stage pattern: Fedora supplies `crun-krun`, `fuse2fs`, and
`gocryptfs`, while Dakota receives only their staged runtime files. RPM and DNF
do not enter the final Dakota image.

Stable and Nvidia install Fedora DX packages after inheriting their finalized
Bluefin bases. Package-created system users and groups must therefore be moved
from `/etc/passwd` and `/etc/group` into the immutable `/usr/lib` account
databases. Treat the late-installed package entries as authoritative by name so
their numeric IDs continue to match installed file ownership and remain
resolvable by `bootc container lint`.

Publish Dakota images with standard `zstd` compression. Do not use
`zstd:chunked`: Dakota's composefs updater rejects those images with
`Unexpected EOF reading tar entry`.

### Dakota 20261208 upstream-parity inventory

The comparison baseline is [Dakota stable-20261208](https://github.com/projectbluefin/dakota/compare/stable-20261201...stable-20261208).
This is an inventory of assembly decisions, not runtime qualification:

| Before | After and disposition |
| --- | --- |
| Fedora `xdg-utils` in the Chrome builder overwrote four base executables. | **Removed:** Dakota's [xdg-utils 1.2.1 element](https://github.com/projectbluefin/dakota/blob/stable-20261208/elements/bluefin/xdg-utils.bst) supplies `xdg-desktop-menu`, `xdg-icon-resource`, `xdg-mime`, and `xdg-settings`. Image assembly checks their executability and version, and checksums all four plus portal `xdg-open`/`xdg-email` before and after the overlay. Signed Chrome extraction, desktop data, icons and headless checks remain. Desktop association and URL behavior still require a session test. |
| Dudley Docker, group bootstrap, Review runtime and virtualization compatibility coexist with upstream devmode. | **Retained:** [upstream devmode](https://github.com/projectbluefin/dakota/blob/stable-20261208/files/just-overrides/devmode.py) and [system recipes](https://github.com/projectbluefin/dakota/blob/stable-20261208/files/just-overrides/system.just) provide opt-in VMM/libvirt setup and NAT lifecycle, not Dudley's Docker Engine or Review runtime. No redundant Dudley NAT lifecycle implementation was identified for removal. Upstream `dx-group` is now a no-op, so Dudley's Dakota recipe explicitly offers to add only the current user to the Docker group, warning of root-equivalent access. The product-local `configure-dev-groups` example remains Bluefin-oriented; on Dakota, use `dudley-docker-group`. Keep Docker/firewalld compatibility and VM data; do not activate virtualization or change groups automatically. |
| DSB's `update.just` overrides the upstream recipe. | **Follow-up in `dsb-common`:** tracked in [joshyorko/dsb-common#196](https://github.com/joshyorko/dsb-common/issues/196). Its [payload selector](https://github.com/joshyorko/dsb-common/blob/main/contract/dudley-payload.v1.json) selects the file for Dakota; `build/install-dakota-just.sh` also copies the entire shared and Dudley recipe directories over inherited paths, independently of the selector. [common#300](https://github.com/projectbluefin/common/pull/300) fixed the commented `LockLayering` match, but the [DSB override](https://github.com/joshyorko/dsb-common/blob/main/system_files/dudley/usr/share/ublue-os/just/update.just) still supplies `toggle-updates`. It also uses `/var/home/linuxbrew` and lacks Dakota's upstream composefs no-op handling. Propose separating the toggle and excluding the override from Dakota, with corresponding Dudley assembly changes; changing the selector alone is insufficient. Test recipe precedence, automatic/manual updates, both Flatpak scopes and Homebrew; retain Fedora Stable/Nvidia compatibility. No shared change is included here. |
| Ghostty, Zsh, desktop shortcuts and Dudley devmode glue customize the inherited image. | **Retained:** [upstream Ghostty](https://github.com/projectbluefin/dakota/blob/stable-20261208/elements/bluefin/ghostty.bst) owns its matching terminfo; Dudley does not install a replacement. Local terminal and shortcut settings preserve Dudley's defaults. The assembled image's `ujust --show toggle-devmode` resolves to the upstream menu rather than DSB's duplicate; upstream `setup-virtualization` and `manage-virtualization` remain separate entry points. |

Installer-media assembly belongs to `joshyorko/dudley-iso`. Keep both Dakota
tags available there: the live environment embeds `dakota-nvidia`, while the
installer selects `dakota` on non-NVIDIA hardware.

## Validation workflows

Dakota pull requests build both image variants without publishing, and
default-branch builds publish only after the workflow's preflight step. Stable
and Nvidia builds are temporarily manual-only. Repository validation also
covers the Justfile, ShellCheck, Renovate configuration, and final image
contracts; reusable Brewfile and Flatpak payload validation belongs in
`dsb-common`.

Project Bluefin Actions supplies the runner setup, preflight, push, signing,
and provenance steps used by the three stream workflows.

## Renovate and digest pins

The central `joshyorko/renovate-config` runner manages updates. Keep
repository-specific matching and grouping in `.github/renovate.json5`; do not
add a repository-local Renovate workflow. Renovate updates the pinned OCI
image references and action versions so builds remain reproducible.
Patchraptor dependency PRs pass the skill-drift check without requiring a
documentation-only change; all other implementation PRs retain that gate.

## Publishing, signing, and provenance

On the default branch, each stream workflow pushes to GHCR, signs the image
keylessly through GitHub Actions OIDC, and publishes GitHub provenance
attestations. CI SBOM publication is intentionally disabled
(`generate-sbom: "false"`).

The repository-local Dagger release path is separate from CI and may use
key-based signing for an ad hoc registry when a signing key is provided.

## Supporting repositories and upstream documentation

- [`dsb-common`](https://github.com/joshyorko/dsb-common) contains reusable
  Dudley and DSB payloads.
- [Project Bluefin](https://projectbluefin.io/) documents the inherited base
  images and platform.
- [bootc documentation](https://containers.github.io/bootc/) covers image
  deployment, updates, and rollback behavior.
- [Universal Blue](https://universal-blue.org/) provides broader upstream
  image documentation.
