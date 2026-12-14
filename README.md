# amneziawg-dietpi-opz3

Prebuilt [AmneziaWG](https://docs.amnezia.org/documentation/amnezia-wg) 3.1 kernel module and tools (`awg`, `awg-quick`) for **DietPi on Orange Pi Zero 3** (Allwinner H618, `current-sunxi64` kernel).

DietPi does not ship an AmneziaWG kernel module, and compiling on the board is slow and heats it up. This repository builds the module on GitHub's native ARM64 runners against the exact kernel headers DietPi publishes, and packs everything into one `.deb`, published in a signed apt repository.

> Unofficial. Not affiliated with DietPi or AmneziaVPN. Tested only on Orange Pi Zero 3 with DietPi (Debian 13 trixie) and kernels `6.18.62` and `6.18.67-current-sunxi64`.

## Install

### From the apt repository (recommended)

The repository is signed and published on GitHub Pages. On the board, as root:

```bash
mkdir -p /etc/apt/keyrings
curl -fsSL https://muradurm.github.io/amneziawg-dietpi-opz3/amneziawg-dietpi-opz3.gpg \
  -o /etc/apt/keyrings/amneziawg-dietpi-opz3.gpg
gpg --show-keys --with-fingerprint /etc/apt/keyrings/amneziawg-dietpi-opz3.gpg
echo "deb [arch=arm64 signed-by=/etc/apt/keyrings/amneziawg-dietpi-opz3.gpg] https://muradurm.github.io/amneziawg-dietpi-opz3/ ./" \
  > /etc/apt/sources.list.d/amneziawg-dietpi-opz3.list
apt update
apt install amneziawg-opz3
```

Check that the fingerprint printed by `gpg` matches `4978 066B BD07 A0CE 5F0F  9C93 3735 D725 F70C 3B35`.

### From a release file

Download the `.deb` from the [latest release](../../releases/latest) and install it:

```bash
apt install ./amneziawg-opz3_*.deb
```

Either way:

```bash
modprobe amneziawg
awg --version
```

The package contains:

- the `amneziawg` kernel module for the kernel it was built for,
- `awg` and `awg-quick` (plus man pages, bash completion and `awg-quick@.service`),
- an empty `/etc/amnezia/amneziawg/` for your configs.

Client example (`/etc/amnezia/amneziawg/awg0.conf`, then `systemctl enable --now awg-quick@awg0`): put in the values your server gave you. Do not use `DNS =` unless `resolvconf` is installed, and keep `AllowedIPs` narrow if you do not want a default route through the tunnel.

## Kernel updates

A kernel module only works with the kernel it was built for. The package therefore depends on the **exact** version of `linux-image-current-sunxi64` it was built against. A workflow runs every day, checks the DietPi repository for a new kernel, builds the matching package and republishes the apt repository.

Update with **`apt update && apt upgrade`**, not `apt dist-upgrade`:

- If the package for the new kernel is already in the repository, `apt upgrade` installs the new kernel and the new module together. Reboot afterwards.
- If DietPi released a kernel and the matching package is not published yet (up to a day), `apt upgrade` keeps the kernel back and the module stays installed. Run it again later.
- `apt dist-upgrade` in that second situation removes `amneziawg-opz3` to make room for the new kernel, and you are left without the module after the reboot.

## What is built

| Component | Source | Version |
|---|---|---|
| Kernel module | [amnezia-vpn/amneziawg-linux-kernel-module](https://github.com/amnezia-vpn/amneziawg-linux-kernel-module) | see `AWG_MODULE_TAG` in [`build.yml`](.github/workflows/build.yml) |
| Tools | [amnezia-vpn/amneziawg-tools](https://github.com/amnezia-vpn/amneziawg-tools) | see `AWG_TOOLS_TAG` in [`build.yml`](.github/workflows/build.yml) |
| Kernel headers | DietPi repository (`https://dietpi.com/apt`, `all orangepizero3`) | latest, or chosen when running the workflow by hand |

`modinfo amneziawg` may show `version: 1.0.0`. That label comes from the upstream Makefile; the actual source version is the tag above.

## Build it yourself

Run the workflow **Build AmneziaWG for DietPi OPz3** from the Actions tab (fork the repo first). Optional inputs: a specific headers version, and `force` to replace an existing release. The build script is [`scripts/build.sh`](scripts/build.sh) and runs in a `debian:trixie` arm64 container.

## Licenses

The scripts and workflow in this repository are MIT licensed. The AmneziaWG kernel module is GPL-2.0 and the tools are GPL-2.0, from their upstream projects; the `.deb` files in releases contain binaries built from those sources.

## Apt repository

[`scripts/make-repo.sh`](scripts/make-repo.sh) builds a flat, signed repository (`Packages`, `Release`, `InRelease`) from the last eight releases. The `repo` job of the workflow signs it with the key stored in the `APT_GPG_PRIVATE_KEY` secret and deploys it to GitHub Pages (Settings, Pages, Source: GitHub Actions). Anyone who can push to this repository or read that secret can ship code that runs as root on the boards that use it.
