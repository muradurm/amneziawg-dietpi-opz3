#!/usr/bin/env bash
# Builds a signed, flat apt repository from the .deb files in $DEBS_DIR.
#
# Environment:
#   DEBS_DIR   directory with the .deb files to publish (required)
#   GPG_FPR    fingerprint of the signing key; the secret key must already be
#              in the gpg keyring and have no passphrase (required)
#   SITE       output directory (default: ./site)
#   BASE_URL   public URL of the repository, used only for the index page
#
# Needs: dpkg-dev (dpkg-scanpackages), apt-utils (apt-ftparchive), gnupg, gzip.
set -euo pipefail

: "${DEBS_DIR:?DEBS_DIR is required}"
: "${GPG_FPR:?GPG_FPR is required}"
SITE="${SITE:-$PWD/site}"
BASE_URL="${BASE_URL:-https://OWNER.github.io/amneziawg-dietpi-opz3}"
KEYNAME="amneziawg-dietpi-opz3"

rm -rf "$SITE"
mkdir -p "$SITE"
# Absolute path: the script changes directory below.
SITE="$(cd "$SITE" && pwd)"
DEBS_DIR="$(cd "$DEBS_DIR" && pwd)"

shopt -s nullglob
count=0
for f in "$DEBS_DIR"/*.deb; do
    base="$(basename "$f")"
    # '+' in a URL path is easy to mangle; the file name does not have to match
    # the version, apt takes the real version from the Packages index.
    cp "$f" "$SITE/${base//+/.}"
    count=$((count + 1))
done
if [ "$count" -eq 0 ]; then
    echo "ERROR: no .deb files in $DEBS_DIR" >&2
    exit 1
fi
echo "Packages in the repository: $count"

cd "$SITE"
dpkg-scanpackages --multiversion --arch arm64 . > Packages
gzip -9nk Packages

apt-ftparchive \
    -o APT::FTPArchive::Release::Origin="$KEYNAME" \
    -o APT::FTPArchive::Release::Label="$KEYNAME" \
    -o APT::FTPArchive::Release::Architectures="arm64" \
    -o APT::FTPArchive::Release::Description="AmneziaWG kernel module for DietPi on Orange Pi Zero 3" \
    release . > Release

gpg --batch --yes --pinentry-mode loopback --passphrase '' \
    -u "$GPG_FPR" --clearsign -o InRelease Release
gpg --batch --yes --pinentry-mode loopback --passphrase '' \
    -u "$GPG_FPR" -abs -o Release.gpg Release
gpg --export "$GPG_FPR" > "$KEYNAME.gpg"
gpg --armor --export "$GPG_FPR" > "$KEYNAME.asc"

# Fail the build if what we just wrote does not verify.
gpg --verify InRelease
gpg --verify Release.gpg Release

cat > index.html <<EOF
<!doctype html>
<meta charset="utf-8">
<title>amneziawg-dietpi-opz3 apt repository</title>
<h1>amneziawg-dietpi-opz3 apt repository</h1>
<p>AmneziaWG kernel module and tools for DietPi on Orange Pi Zero 3 (arm64).
Source and instructions: <a href="https://github.com/${GITHUB_REPOSITORY:-OWNER/amneziawg-dietpi-opz3}">GitHub</a>.</p>
<pre>
mkdir -p /etc/apt/keyrings
curl -fsSL ${BASE_URL}/${KEYNAME}.gpg -o /etc/apt/keyrings/${KEYNAME}.gpg
echo "deb [arch=arm64 signed-by=/etc/apt/keyrings/${KEYNAME}.gpg] ${BASE_URL}/ ./" \\
  &gt; /etc/apt/sources.list.d/${KEYNAME}.list
</pre>
<p>Signing key fingerprint: <code>${GPG_FPR}</code></p>
EOF

echo "Repository written to $SITE:"
ls -l "$SITE"
