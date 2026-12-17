#!/bin/sh
# Cross-compile a fully static conntrack (the command-line tool only, not conntrackd/nfct) for the ASUS RT-AX89X.
# Needs on the build machine: gcc-arm-linux-gnueabihf, make, pkg-config, dpkg-dev, and deb-src lines for Debian trixie.
# Output: ./work/conntrack-armhf-static
# NOT USABLE on the RT-AX89X stock firmware 3.0.0.4.388_33812 (tested 2026-12-17): its kernel has no ctnetlink, so every
# command ends with "mnl_socket_open: Protocol not supported". Kept for firmwares that have it; not shipped in bin/.
set -eu
MNL_VER=1.0.5-3
NFNL_VER=1.0.2-3
CT_LIB_VER=1.1.0-1
CT_VER=1:1.4.8-2
HOST=arm-linux-gnueabihf
HERE=$(cd "$(dirname "$0")" && pwd)
W=$HERE/work
mkdir -p "$W" && cd "$W"
[ -d libmnl-1.0.5 ] && [ -d libnfnetlink-1.0.2 ] && [ -d libnetfilter-conntrack-1.1.0 ] && [ -d conntrack-tools-1.4.8 ] ||
  apt-get source libmnl=$MNL_VER libnfnetlink=$NFNL_VER libnetfilter-conntrack=$CT_LIB_VER conntrack-tools=$CT_VER
P=$W/out-conntrack
rm -rf "$P"
# Only our own static libraries may be found, never the laptop's.
export PKG_CONFIG_LIBDIR="$P/lib/pkgconfig" PKG_CONFIG_PATH=
(
  # touch: a Debian patch edits tests/Makefile.am, which would otherwise make the build call for automake.
  for d in libmnl-1.0.5 libnfnetlink-1.0.2 libnetfilter-conntrack-1.1.0; do
    ( cd $d && find . -name Makefile.in -exec touch {} + && { [ ! -f Makefile ] || make distclean >/dev/null 2>&1 || true; } &&
      ./configure --host=$HOST --prefix="$P" --disable-shared --enable-static CFLAGS="-Os" &&
      make -j"$(nproc)" && make install )
  done
  cd conntrack-tools-1.4.8
  [ ! -f Makefile ] || make distclean >/dev/null 2>&1 || true
  # cthelper/cttimeout/systemd/libtirpc are only used by conntrackd and nfct, which are not built.
  ./configure --host=$HOST --disable-cthelper --disable-cttimeout --disable-systemd \
      LIBTIRPC_CFLAGS=" " LIBTIRPC_LIBS=" " CFLAGS="-Os" LDFLAGS="-static"
  make -C extensions -j"$(nproc)"
  make -C src -j"$(nproc)" conntrack LDFLAGS="-all-static"
) > "$W/conntrack.log" 2>&1
$HOST-strip -o "$W/conntrack-armhf-static" conntrack-tools-1.4.8/src/conntrack
file "$W/conntrack-armhf-static"
sha256sum "$W/conntrack-armhf-static"
