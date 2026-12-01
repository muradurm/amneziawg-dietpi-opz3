# amneziawg-dietpi-opz3

Prebuilt [AmneziaWG](https://docs.amnezia.org/documentation/amnezia-wg) 3.1 kernel module and tools (`awg`, `awg-quick`) for **DietPi on Orange Pi Zero 3** (Allwinner H618, `current-sunxi64` kernel).

DietPi does not ship an AmneziaWG kernel module, and compiling on the board is slow and heats it up. This repository builds the module on GitHub's native ARM64 runners against the exact kernel headers DietPi publishes, and packs everything into one `.deb`.

> Unofficial. Not affiliated with DietPi or AmneziaVPN. Tested only on Orange Pi Zero 3 with DietPi (Debian 13 trixie) and kernel `6.18.62-current-sunxi64`.

## Install

Download the `.deb` from the [latest release](../../releases/latest) and install it on the board:

```bash
apt install ./amneziawg-opz3_*.deb
modprobe amneziawg
awg --version
```

The package contains:

- the `amneziawg` kernel module for the kernel it was built for,
- `awg` and `awg-quick` (plus man pages, bash completion and `awg-quick@.service`),
- an empty `/etc/amnezia/amneziawg/` for your configs.

Client example (`/etc/amnezia/amneziawg/awg0.conf`, then `systemctl enable --now awg-quick@awg0`): put in the values your server gave you. Do not use `DNS =` unless `resolvconf` is installed, and keep `AllowedIPs` narrow if you do not want a default route through the tunnel.

## Kernel updates

A kernel module only works with the kernel it was built for. The package therefore depends on the **exact** version of `linux-image-current-sunxi64` it was built against. Consequences:

- `apt dist-upgrade` will keep the kernel back until a package for the new kernel is installed.
- A workflow runs every day, checks the DietPi repository for a new kernel and publishes a new release when it finds one. Install the new `.deb` first, then upgrade the kernel and reboot.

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
