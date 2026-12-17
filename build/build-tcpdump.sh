#!/bin/sh
# Cross-compile a fully static tcpdump for the ASUS RT-AX89X (armv7l, uClibc userland, no libpcap).
# Needs on the build machine: gcc-arm-linux-gnueabihf, flex, bison, make, dpkg-dev, and deb-src lines for Debian trixie.
# Output: ./work/tcpdump-armhf-static
set -eu
PCAP_VER=1.10.5-2
TCPDUMP_VER=4.99.5-2
HOST=arm-linux-gnueabihf
HERE=$(cd "$(dirname "$0")" && pwd)
W=$HERE/work
mkdir -p "$W" && cd "$W"
[ -d libpcap-1.10.5 ] && [ -d tcpdump-4.99.5 ] || apt-get source libpcap=$PCAP_VER tcpdump=$TCPDUMP_VER
P=$W/out
( cd libpcap-1.10.5 &&
  ./configure --host=$HOST --prefix="$P" --disable-shared --with-pcap=linux --without-libnl \
      --disable-dbus --disable-bluetooth --disable-usb --disable-rdma --disable-netmap CFLAGS="-Os" &&
  make -j"$(nproc)" && make install ) > "$W/libpcap.log" 2>&1
( cd tcpdump-4.99.5 &&
  PKG_CONFIG=/bin/false ./configure --host=$HOST --without-crypto --without-cap-ng --without-smi --disable-smb \
      CFLAGS="-Os -I$P/include" LDFLAGS="-static -L$P/lib" LIBS="-lpcap" ac_cv_path_PCAP_CONFIG="$P/bin/pcap-config" &&
  make -j"$(nproc)" ) > "$W/tcpdump.log" 2>&1
$HOST-strip -o "$W/tcpdump-armhf-static" tcpdump-4.99.5/tcpdump
file "$W/tcpdump-armhf-static"
sha256sum "$W/tcpdump-armhf-static"
