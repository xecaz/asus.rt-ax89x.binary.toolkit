#!/bin/sh
# Cross-compile a fully static busybox (upstream default applet set) for the ASUS RT-AX89X (armv7l, kernel 4.4.60).
# Needs on the build machine: gcc-arm-linux-gnueabihf, make, dpkg-dev, and deb-src lines for Debian trixie.
# Output: ./work/busybox-armhf-static
# On the router it is NOT installed over the firmware's busybox: run applets as `/jffs/busybox <applet> ...`.
set -eu
BB_VER=1:1.37.0-6
HOST=arm-linux-gnueabihf
HERE=$(cd "$(dirname "$0")" && pwd)
W=$HERE/work
mkdir -p "$W" && cd "$W"
[ -d busybox-1.37.0 ] || apt-get source busybox=$BB_VER
B=$W/busybox-build
rm -rf "$B" && mkdir -p "$B"
(
  export KCONFIG_NOTIMESTAMP=1 SOURCE_DATE_EPOCH=1700000000
  M="make -C $W/busybox-1.37.0 O=$B ARCH=arm CROSS_COMPILE=$HOST-"
  $M defconfig
  cd "$B"
  set_opt() { sed -i -e "s|^# CONFIG_$1 is not set\$|CONFIG_$1=$2|" -e "s|^CONFIG_$1=.*\$|CONFIG_$1=$2|" .config; }
  unset_opt() { sed -i -e "s|^CONFIG_$1=.*\$|# CONFIG_$1 is not set|" .config; }
  set_opt STATIC y
  unset_opt PIE
  unset_opt FEATURE_SUID           # never installed setuid
  unset_opt FEATURE_SUID_CONFIG
  unset_opt TC                     # needs CBQ kernel headers that Linux 6.8+ removed
  unset_opt FEATURE_TC_INGRESS
  unset_opt SELINUX
  unset_opt PAM
  yes "" | $M oldconfig
  $M -j"$(nproc)" busybox
) > "$W/busybox.log" 2>&1
$HOST-strip -o "$W/busybox-armhf-static" "$B/busybox"
file "$W/busybox-armhf-static"
sha256sum "$W/busybox-armhf-static"
