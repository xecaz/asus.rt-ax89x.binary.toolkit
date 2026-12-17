# ASUS RT-AX89X binary toolkit

<p align="center"><img src="asus.rt-ax89x.jpg" alt="ASUS RT-AX89X router" width="360"></p>

Static network tools for the ASUS RT-AX89X running **stock ASUSWRT firmware**. The firmware has no packet capture or
scanning tools and no package manager. These binaries need nothing from the router: enable SSH, copy them to `/jffs`, run them.

Use them only on a router and a network that you own or are allowed to test.

## What is in `bin/`

| File | Tool | Version | Size | Notes |
|---|---|---|---|---|
| `tcpdump` | tcpdump | 4.99.5 (libpcap 1.10.5) | 1.3 MB | packet capture; built without OpenSSL, libcap-ng, libsmi |
| `busybox` | BusyBox | 1.37.0 | 1.5 MB | upstream default applet set (`nc`, `uniq`, `sha256sum`, `strings`, `timeout`, `tar`, ...); `tc` left out |
| `nmap` | Nmap | 7.95 | 6.4 MB | with OpenSSL 3.5.10, libssh2 1.11.1, Lua 5.4.7 (NSE), PCRE2 10.46, zlib 1.3.1, liblinear 2.3.0 |
| `ncat` | Ncat (from Nmap) | 7.95 | 3.4 MB | `nc` with TLS, proxies and `--exec` |
| `nmap-data.tar.gz` | Nmap data files | 7.95 | 5.2 MB (22 MB unpacked) | service and OS databases, NSE scripts and libraries; unpacks to `share/nmap` and `share/ncat` |
| `SHA256SUMS` | | | | checksums of the files above |

All binaries are ELF 32-bit ARM (ARMv7, hard float, Thumb-2), **statically linked** against glibc 2.41 and stripped.
Everything together takes about 35 MB on the router; without nmap's data files 13 MB.

All four programs were run on the router described below on 2026-12-17: capture with `tcpdump`; `busybox` applets; an `nmap` SYN
scan with service detection and NSE scripts (`ssl-cert`, `ssh2-enum-algos`); `ncat --ssl`.

**Not included: `conntrack`.** It builds (`build/build-conntrack.sh`) but cannot work on this firmware: the kernel has no
conntrack netlink interface (`ctnetlink`), so it stops with "Protocol not supported". Read `/proc/net/nf_conntrack` instead.

## The router they were built for

- ASUS RT-AX89X, stock firmware 3.0.0.4.388_33812, Linux 4.4.60 `armv7l` (Qualcomm, VFP and NEON), uClibc userland, BusyBox 1.25.1.
- `/` is a read-only squashfs and full. `/jffs` is writable flash (about 95 MB free) and programs can run from it. `/tmp` is RAM.
- Other ARMv7 hard-float routers with a kernel of 3.2 or newer will probably run the binaries too. That has not been tested.

## Install

### 1. Enable SSH on the router
In the web interface: **Administration > System > Service**.
- **Enable SSH**: `LAN only`
- **SSH Port**: 22
- **Authorized Keys**: paste your public key (`~/.ssh/id_ed25519.pub`)
- Apply.

Check: `ssh admin@192.168.50.1 uname -a` (the login name is the one of the web interface; the address is the ASUS default).

### 2. Upload
The firmware's SSH server (dropbear) has no `sftp`, and the router silently drops connections for a few minutes when you open
many in a row. So open **one** connection and reuse it:

    R=admin@192.168.50.1
    S="-o ControlMaster=auto -o ControlPath=$HOME/.ssh/cm-%r@%h -o ControlPersist=600"

    cd bin
    for f in tcpdump busybox nmap ncat; do
        ssh $S $R "cat > /jffs/$f && chmod 700 /jffs/$f" < $f
    done

Nmap also needs its data files (skip this if you did not upload `nmap`):

    ssh $S $R 'cat > /tmp/nmap-data.tar.gz' < nmap-data.tar.gz
    ssh $S $R 'cd /jffs && /jffs/busybox tar xzf /tmp/nmap-data.tar.gz && rm /tmp/nmap-data.tar.gz'

That creates `/jffs/share/nmap`, which is where this build of nmap looks for its data (it is compiled for the prefix `/jffs`,
so `nmap` and `ncat` must sit directly in `/jffs`).

### 3. Verify
    ssh $S $R 'cd /jffs && /jffs/busybox sha256sum tcpdump busybox nmap ncat'

Compare with `bin/SHA256SUMS`. (The firmware's own busybox has no `sha256sum`, only `md5sum`.)

### Remove
    ssh $S $R 'rm -rf /jffs/tcpdump /jffs/busybox /jffs/nmap /jffs/ncat /jffs/share'

A factory reset wipes `/jffs`; a firmware update may. Installing again is the same copy.

## Use

    # capture one device's traffic to a file on your computer
    ssh $S $R '/jffs/tcpdump -n -i br0 -s 0 -U -w - host 192.168.50.123' > capture.pcap

    # busybox applets that the firmware lacks
    ssh $S $R '/jffs/busybox nc -zv 192.168.50.123 80'
    ssh $S $R '/jffs/busybox --list'

    # connections of one device, from the kernel's table
    ssh $S $R '/jffs/busybox grep -F "src=192.168.50.123 " /proc/net/nf_conntrack'

    # scan one device, with service detection and a script
    ssh $S $R '/jffs/nmap -n -sS -sV --script ssl-cert 192.168.50.123'

    # talk TLS to a port
    ssh $S $R '/jffs/ncat --ssl 192.168.50.123 443'

Things to know:
- **Prefer numeric addresses** (`tcpdump -n`, `nmap -n`). Name lookups in a static glibc program are not guaranteed on a
  router with another libc. A lookup with `ncat` did work in the test; user and service names were not tested.
- Interfaces on this router: `br0` (LAN: wired ports and Wi-Fi), `eth3` (WAN), `ath0` (2.4 GHz), `ath1` (5 GHz).
- The router's hardware acceleration moves fast or long-lived flows past the kernel, so `tcpdump` may not see all of their packets.
- `busybox` is not installed over the firmware's own: call applets as `/jffs/busybox <applet>`.
- Binaries on `/jffs` survive a reboot. Nothing here starts by itself or changes the firmware, nvram or boot scripts.

## How it was built

Everything is cross-compiled on Debian 13 (trixie, amd64) with Debian's own cross compiler, from **Debian source packages**
(`apt-get source`, signed, pinned by version). No prebuilt binaries from elsewhere.

The router's C library is uClibc, and nothing built on Debian links against it. So every binary is linked fully static
(`-static`) against Debian's armhf glibc, and all libraries a tool needs are built first as static libraries.

Build machine packages: `gcc-arm-linux-gnueabihf`, `g++-arm-linux-gnueabihf` (nmap only), `make`, `flex`, `bison`,
`pkg-config`, `perl`, `dpkg-dev`, and `deb-src` lines for trixie in the apt sources.

| Script | Builds | Debian source packages |
|---|---|---|
| `build/build-tcpdump.sh` | `tcpdump` | `libpcap` 1.10.5-2, `tcpdump` 4.99.5-2 |
| `build/build-busybox.sh` | `busybox` | `busybox` 1:1.37.0-6 |
| `build/build-conntrack.sh` | `conntrack` (not in `bin/`, see above) | `libmnl` 1.0.5-3, `libnfnetlink` 1.0.2-3, `libnetfilter-conntrack` 1.1.0-1, `conntrack-tools` 1:1.4.8-2 |
| `build/build-nmap.sh` | `nmap`, `ncat`, `nmap-data.tar.gz` | `nmap` 7.95+dfsg-3, `openssl` 3.5.10-1~deb13u1, `libssh2` 1.11.1-1+deb13u2, `zlib` 1:1.3.dfsg+really1.3.1-1+deb13u1, `pcre2` 10.46-1~deb13u3, `lua5.4` 5.4.7-1, `liblinear` 2.3.0+dfsg-5, plus `libpcap` from the tcpdump build |

Run a script from anywhere; it downloads the sources into `build/work/`, builds there, and prints the checksum of the result
(`build/work/<tool>-armhf-static`). Copy the result into `bin/` and update `bin/SHA256SUMS`.

Notes per tool:
- **tcpdump**: libpcap with the Linux capture backend only (no libnl, D-Bus, Bluetooth, USB, RDMA).
- **busybox**: `make defconfig`, then `CONFIG_STATIC=y`; switched off: `tc` (needs kernel headers that Linux 6.8 removed), setuid support, PIE.
- **conntrack**: only `src/conntrack` is built, so the libraries that `conntrackd` needs (libtirpc, cthelper, cttimeout, queue) are not.
- **nmap**: Debian's nmap source has the bundled libraries removed, so each one is built from its own Debian source package.
  OpenSSL is built with `no-shared no-module`, which puts the legacy provider (MD4, RC4, DES, used by some NSE scripts)
  inside `libcrypto`. Debian's liblinear source has no BLAS; `build/src/blas-mini.c` supplies the four small routines it
  calls (written for this project, about 50 lines). Zenmap, Ndiff and Nping are not built. Install prefix is `/jffs`.
- The linker warns that `getpwnam`, `getservbyname`, `getaddrinfo` and similar "require at run time the shared libraries
  from the glibc version used for linking". That is expected for static glibc and is the reason for the numeric options.

## Layout

    bin/      the binaries for the router and SHA256SUMS
    build/    one build script per tool; build/src/ holds the one source file written for this project

## Licences and source

The binaries are built from unmodified Debian source packages (with Debian's patches) at the versions in the table above;
the build scripts fetch exactly those. Debian keeps every version at <https://snapshot.debian.org/>.

- tcpdump, libpcap: BSD 3-clause
- BusyBox: GPL-2.0
- Nmap, Ncat and the Nmap data files: Nmap Public Source License (<https://nmap.org/npsl/>)
- OpenSSL: Apache-2.0; libssh2: BSD 3-clause; zlib: zlib licence; PCRE2: BSD 3-clause; Lua: MIT; liblinear: BSD 3-clause
- glibc (linked into every binary): LGPL-2.1-or-later
- The build scripts and `build/src/blas-mini.c` in this repository: see the repository licence, or ask the author if there is none.

This project is not affiliated with ASUS or with any of the projects above.
