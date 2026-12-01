#!/usr/bin/env bash
# Builds the AmneziaWG kernel module + tools for DietPi on Orange Pi Zero 3
# (sunxi64 kernel) and packs them into one .deb.
#
# Meant to run as root inside a Debian 13 (trixie) arm64 container.
#
# Environment:
#   AWG_MODULE_TAG   tag of amnezia-vpn/amneziawg-linux-kernel-module (required)
#   AWG_TOOLS_TAG    tag of amnezia-vpn/amneziawg-tools (required)
#   HEADERS_VERSION  version of linux-headers-current-sunxi64 to build for
#                    (empty = latest in the DietPi repo)
#   OUT              output directory (default: ./out)
#   GH_TOKEN, GITHUB_REPOSITORY
#                    if set, the build is skipped when a release for this
#                    module/tools/headers combination already exists
#   FORCE            "true" = build even if the release exists
set -euo pipefail

: "${AWG_MODULE_TAG:?AWG_MODULE_TAG is required}"
: "${AWG_TOOLS_TAG:?AWG_TOOLS_TAG is required}"
HEADERS_VERSION="${HEADERS_VERSION:-}"
OUT="${OUT:-$PWD/out}"
FORCE="${FORCE:-false}"
DIETPI_REPO="https://dietpi.com/apt"

export DEBIAN_FRONTEND=noninteractive
WORK="$(mktemp -d)"
mkdir -p "$OUT"

echo "::group::Install build dependencies"
apt-get update
apt-get install -y --no-install-recommends \
    ca-certificates curl git gh build-essential kmod bc flex bison \
    libssl-dev libelf-dev dwarves python3-minimal dpkg-dev
echo "::endgroup::"

echo "::group::Find DietPi kernel headers"
# DietPi's repo is only used to download the headers package; it is removed
# again before anything is installed. The download goes over HTTPS and the
# SHA256 of the file is printed below for the record.
echo "deb [trusted=yes] ${DIETPI_REPO} all orangepizero3" \
    > /etc/apt/sources.list.d/dietpi-opz3.list
apt-get update

if [ -z "$HEADERS_VERSION" ]; then
    HEADERS_VERSION="$(apt-cache policy linux-headers-current-sunxi64 | awk '/Candidate:/ {print $2}')"
fi
if [ -z "$HEADERS_VERSION" ] || [ "$HEADERS_VERSION" = "(none)" ]; then
    echo "ERROR: could not determine linux-headers-current-sunxi64 version" >&2
    exit 1
fi
echo "Headers version: $HEADERS_VERSION"

# The kernel image package must exist with the same version: the .deb we
# build depends on it by exact version.
if ! apt-cache madison linux-image-current-sunxi64 | awk '{print $3}' | grep -qx "$HEADERS_VERSION"; then
    echo "ERROR: linux-image-current-sunxi64 $HEADERS_VERSION not found in the DietPi repo" >&2
    exit 1
fi

MODVER="${AWG_MODULE_TAG#v}"
TAG="awg-${MODVER}_headers-${HEADERS_VERSION}"
echo "Release tag: $TAG"

if [ -n "${GH_TOKEN:-}" ] && [ -n "${GITHUB_REPOSITORY:-}" ] && [ "$FORCE" != "true" ]; then
    if gh release view "$TAG" --repo "$GITHUB_REPOSITORY" >/dev/null 2>&1; then
        echo "Release $TAG already exists, nothing to do."
        echo "::endgroup::"
        exit 0
    fi
fi

(cd "$WORK" && apt-get download "linux-headers-current-sunxi64=${HEADERS_VERSION}")
HEADERS_DEB="$(ls "$WORK"/linux-headers-current-sunxi64_*.deb)"
sha256sum "$HEADERS_DEB"
rm -f /etc/apt/sources.list.d/dietpi-opz3.list
apt-get update
echo "::endgroup::"

echo "::group::Install kernel headers"
apt-get install -y "$HEADERS_DEB"
KDIRS=(/usr/src/linux-headers-*-current-sunxi64)
if [ "${#KDIRS[@]}" -ne 1 ] || [ ! -d "${KDIRS[0]}" ]; then
    echo "ERROR: expected exactly one /usr/src/linux-headers-*-current-sunxi64, got: ${KDIRS[*]}" >&2
    exit 1
fi
KDIR="${KDIRS[0]}"
KREL="${KDIR#/usr/src/linux-headers-}"
echo "Kernel release: $KREL"
echo "::endgroup::"

echo "::group::Build kernel module ($AWG_MODULE_TAG)"
git clone --branch "$AWG_MODULE_TAG" --depth 1 \
    https://github.com/amnezia-vpn/amneziawg-linux-kernel-module.git "$WORK/module"
MODULE_COMMIT="$(git -C "$WORK/module" rev-parse --short=7 HEAD)"
make -C "$WORK/module/src" -j"$(nproc)" KERNELRELEASE="$KREL" KERNELDIR="$KDIR"
KO="$WORK/module/src/amneziawg.ko"
# Drop debug info to keep the module small (vermagic and code are untouched).
ls -l "$KO"
strip --strip-debug "$KO"
ls -l "$KO"
VERMAGIC="$(modinfo -F vermagic "$KO")"
echo "vermagic: $VERMAGIC"
if [ "${VERMAGIC%% *}" != "$KREL" ]; then
    echo "ERROR: vermagic does not match kernel release $KREL" >&2
    exit 1
fi
echo "::endgroup::"

echo "::group::Build tools ($AWG_TOOLS_TAG)"
PKG="$WORK/pkg"
mkdir -p "$PKG"
git clone --branch "$AWG_TOOLS_TAG" --depth 1 \
    https://github.com/amnezia-vpn/amneziawg-tools.git "$WORK/tools"
TOOLS_COMMIT="$(git -C "$WORK/tools" rev-parse --short=7 HEAD)"
make -C "$WORK/tools/src" -j"$(nproc)" \
    WITH_WGQUICK=yes WITH_SYSTEMDUNITS=yes DESTDIR="$PKG" install
echo "::endgroup::"

echo "::group::Create .deb"
install -D -m 644 "$KO" "$PKG/usr/lib/modules/${KREL}/updates/amneziawg.ko"

# dpkg splits the version at the last hyphen: upstream = 3.1.x-NN+kX.Y.Z,
# revision = DietPi headers version with hyphens replaced by dots.
DEB_REV="${HEADERS_VERSION//-/.}"
DEB_VERSION="${MODVER}+k${KREL%%-*}-${DEB_REV}"
DEB_NAME="amneziawg-opz3_${DEB_VERSION}_arm64.deb"

mkdir -p "$PKG/DEBIAN"
cat > "$PKG/DEBIAN/control" <<EOF
Package: amneziawg-opz3
Version: ${DEB_VERSION}
Architecture: arm64
Maintainer: amneziawg-dietpi-opz3 <noreply@users.noreply.github.com>
Depends: linux-image-current-sunxi64 (= ${HEADERS_VERSION}), kmod, iproute2
Section: net
Priority: optional
Homepage: https://github.com/${GITHUB_REPOSITORY:-OWNER/amneziawg-dietpi-opz3}
Description: AmneziaWG kernel module and tools for DietPi on Orange Pi Zero 3
 Prebuilt amneziawg kernel module (${AWG_MODULE_TAG}, commit ${MODULE_COMMIT})
 and tools awg/awg-quick (${AWG_TOOLS_TAG}, commit ${TOOLS_COMMIT}) built
 against the DietPi kernel ${KREL} (package ${HEADERS_VERSION}).
 The package depends on that exact kernel version, so apt will not upgrade
 the kernel without a matching rebuild of this package.
EOF

cat > "$PKG/DEBIAN/postinst" <<EOF
#!/bin/sh
set -e
depmod -a ${KREL} || true
exit 0
EOF
cat > "$PKG/DEBIAN/postrm" <<EOF
#!/bin/sh
set -e
depmod -a ${KREL} || true
exit 0
EOF
chmod 755 "$PKG/DEBIAN/postinst" "$PKG/DEBIAN/postrm"

dpkg-deb --root-owner-group --build "$PKG" "$OUT/$DEB_NAME"
dpkg-deb --info "$OUT/$DEB_NAME"
dpkg-deb --contents "$OUT/$DEB_NAME"
(cd "$OUT" && sha256sum "$DEB_NAME" > SHA256SUMS)
echo "::endgroup::"

cat > "$OUT/notes.md" <<EOF
AmneziaWG kernel module and tools for **DietPi on Orange Pi Zero 3**.

| Component | Version |
|---|---|
| Kernel module | \`${AWG_MODULE_TAG}\` (commit \`${MODULE_COMMIT}\`) |
| Tools (awg, awg-quick) | \`${AWG_TOOLS_TAG}\` (commit \`${TOOLS_COMMIT}\`) |
| Built for kernel | \`${KREL}\` (DietPi package \`${HEADERS_VERSION}\`) |

Install on the board:

\`\`\`bash
apt install ./${DEB_NAME}
\`\`\`

\`modinfo amneziawg\` may print \`version: 1.0.0\`; that label comes from the
upstream Makefile and does not reflect the source version listed above.

SHA256:

\`\`\`
$(cat "$OUT/SHA256SUMS")
\`\`\`
EOF

cat > "$OUT/meta.env" <<EOF
TAG='${TAG}'
TITLE='AmneziaWG ${MODVER} for DietPi kernel ${KREL}'
EOF

echo "Built $DEB_NAME"
