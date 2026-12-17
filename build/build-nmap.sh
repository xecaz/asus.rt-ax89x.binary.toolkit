#!/bin/sh
# Cross-compile fully static nmap + ncat (with OpenSSL, libssh2, Lua/NSE, PCRE2, zlib, liblinear) for the ASUS RT-AX89X.
# Needs on the build machine: gcc-arm-linux-gnueabihf, g++-arm-linux-gnueabihf, make, perl, dpkg-dev,
# and deb-src lines for Debian trixie. libpcap comes from build-tcpdump.sh (./work/out).
# Output: ./work/nmap-armhf-static, ./work/ncat-armhf-static, ./work/nmap-data.tar.gz (unpacks to share/nmap, share/ncat)
# Install prefix on the router is /jffs: binaries as /jffs/nmap and /jffs/ncat, data files in /jffs/share/nmap.
# Finished libraries are kept in ./work/out-nmap; delete that folder to rebuild them.
set -eu
ZLIB_VER=1:1.3.dfsg+really1.3.1-1+deb13u1
OPENSSL_VER=3.5.10-1~deb13u1
PCRE2_VER=10.46-1~deb13u3
SSH2_VER=1.11.1-1+deb13u2
LUA_VER=5.4.7-1
LINEAR_VER=2.3.0+dfsg-5
NMAP_VER=7.95+dfsg-3
HOST=arm-linux-gnueabihf
PREFIX=/jffs
HERE=$(cd "$(dirname "$0")" && pwd)
W=$HERE/work
J=$(nproc)
mkdir -p "$W" && cd "$W"
S_ZLIB=$W/zlib-1.3.dfsg+really1.3.1
S_SSL=$W/openssl-3.5.10
S_PCRE=$W/pcre2-10.46
S_SSH2=$W/libssh2-1.11.1
S_LUA=$W/lua5.4-5.4.7
S_LINEAR=$W/liblinear-2.3.0+dfsg
S_NMAP=$W/nmap-7.95+dfsg
[ -d "$S_ZLIB" ] && [ -d "$S_SSL" ] && [ -d "$S_PCRE" ] && [ -d "$S_SSH2" ] && [ -d "$S_LUA" ] && [ -d "$S_LINEAR" ] && [ -d "$S_NMAP" ] ||
  apt-get source zlib=$ZLIB_VER openssl=$OPENSSL_VER pcre2=$PCRE2_VER libssh2=$SSH2_VER lua5.4=$LUA_VER liblinear=$LINEAR_VER nmap=$NMAP_VER
[ -f "$W/out/lib/libpcap.a" ] || "$HERE/build-tcpdump.sh"
PCAP=$W/out
P=$W/out-nmap
B=$W/nmap-deps-build
mkdir -p "$P/lib" "$P/include" "$B"
export PKG_CONFIG=/bin/false SOURCE_DATE_EPOCH=1700000000
LOG=$W/nmap.log
: > "$LOG"
# A Debian patch that edits Makefile.am/configure.ac must not make the build call for automake/autoconf.
fresh() { ( cd "$1" && touch aclocal.m4 && touch configure && find . -name Makefile.in -exec touch {} + &&
            find . -name 'config.h.in' -exec touch {} + ); }
step() { echo "== $1" | tee -a "$LOG"; }

if [ ! -f "$P/.zlib" ]; then step zlib
  ( rm -rf "$B/zlib" && mkdir "$B/zlib" && cd "$B/zlib" &&
    CHOST=$HOST CFLAGS="-Os" "$S_ZLIB/configure" --static --prefix="$P" &&
    make -j"$J" libz.a && make install ) >> "$LOG" 2>&1
  touch "$P/.zlib"
fi

if [ ! -f "$P/.openssl" ]; then step openssl
  # no-module: the legacy provider (MD4, RC4, DES: used by NSE scripts) is built into libcrypto.
  ( rm -rf "$B/openssl" && mkdir "$B/openssl" && cd "$B/openssl" &&
    "$S_SSL/Configure" linux-armv4 --cross-compile-prefix=$HOST- --prefix="$P" --libdir=lib --openssldir=$PREFIX/ssl \
        no-shared no-module no-tests no-docs no-apps no-engine enable-weak-ssl-ciphers -Os &&
    make -j"$J" build_libs && make install_dev ) >> "$LOG" 2>&1
  touch "$P/.openssl"
fi

if [ ! -f "$P/.pcre2" ]; then step pcre2
  ( fresh "$S_PCRE" && rm -rf "$B/pcre2" && mkdir "$B/pcre2" && cd "$B/pcre2" &&
    "$S_PCRE/configure" --host=$HOST --prefix="$P" --disable-shared --enable-static \
        --disable-pcre2grep-libz --disable-pcre2grep-libbz2 --disable-pcre2test-libreadline CFLAGS="-Os" &&
    make -j"$J" libpcre2-8.la && make install-libLTLIBRARIES install-nodist_includeHEADERS install-includeHEADERS ) >> "$LOG" 2>&1
  touch "$P/.pcre2"
fi

if [ ! -f "$P/.libssh2" ]; then step libssh2
  ( fresh "$S_SSH2" && rm -rf "$B/libssh2" && mkdir "$B/libssh2" && cd "$B/libssh2" &&
    "$S_SSH2/configure" --host=$HOST --prefix="$P" --disable-shared --enable-static --with-crypto=openssl \
        --with-libssl-prefix="$P" --with-libz --with-libz-prefix="$P" --disable-examples-build --disable-docker-tests \
        --disable-sshd-tests CFLAGS="-Os" CPPFLAGS="-I$P/include" LDFLAGS="-L$P/lib" LIBS="-latomic" &&
    make -j"$J" -C src && make -C src install && make install-includeHEADERS ) >> "$LOG" 2>&1
  touch "$P/.libssh2"
fi

if [ ! -f "$P/.lua" ]; then step lua
  # Debian's Makefile builds with libtool; compile the library directly as upstream does (C, POSIX, no dlopen).
  # Debian's luaconf.h includes a generated header that only defines the multiarch name (used in module search paths).
  ( rm -rf "$B/lua" && mkdir "$B/lua" && cd "$B/lua" &&
    echo "#define DEB_HOST_MULTIARCH \"$HOST\"" > lua5.4-deb-multiarch.h && cp lua5.4-deb-multiarch.h "$P/include/" &&
    for f in "$S_LUA"/src/l*.c; do
      case $(basename "$f") in lua.c|luac.c) continue ;; esac
      $HOST-gcc -std=gnu99 -Os -Wall -DLUA_COMPAT_5_3 -DLUA_USE_POSIX -I. -c "$f" || exit 1
    done &&
    rm -f "$P/lib/liblua.a" && $HOST-ar rcD "$P/lib/liblua.a" ./*.o && $HOST-ranlib -D "$P/lib/liblua.a" &&
    cp "$S_LUA"/src/lua.h "$S_LUA"/src/luaconf.h "$S_LUA"/src/lualib.h "$S_LUA"/src/lauxlib.h "$S_LUA"/src/lua.hpp "$P/include/" ) >> "$LOG" 2>&1
  touch "$P/.lua"
fi

command -v $HOST-g++ >/dev/null || { echo "missing: $HOST-g++ (Debian package g++-arm-linux-gnueabihf)" | tee -a "$LOG"; exit 3; }

if [ ! -f "$P/.liblinear" ]; then step liblinear
  # Debian's source has no BLAS; src/blas-mini.c supplies the four routines it needs.
  ( rm -rf "$B/liblinear" && mkdir "$B/liblinear" && cd "$B/liblinear" &&
    $HOST-g++ -Os -c "$S_LINEAR/linear.cpp" "$S_LINEAR/tron.cpp" &&
    $HOST-gcc -Os -c "$HERE/src/blas-mini.c" &&
    rm -f "$P/lib/liblinear.a" && $HOST-ar rcD "$P/lib/liblinear.a" linear.o tron.o blas-mini.o && $HOST-ranlib -D "$P/lib/liblinear.a" &&
    cp "$S_LINEAR/linear.h" "$P/include/" ) >> "$LOG" 2>&1
  touch "$P/.liblinear"
fi

step nmap
NB=$W/nmap-build
ROOT=$W/nmap-root
rm -rf "$NB" "$ROOT"
cp -a "$S_NMAP" "$NB"
( cd "$NB" && fresh . &&
  for d in nbase nsock/src ncat libdnet-stripped libnetutil; do [ ! -f $d/configure ] || fresh $d; done &&
  # LIBS: what the static libraries need from each other; -llinear because configure leaves it out when given a DIR.
  ./configure --host=$HOST --prefix=$PREFIX --without-zenmap --without-ndiff --without-nping \
      --with-libpcap="$PCAP" --with-openssl="$P" --with-libpcre="$P" --with-libz="$P" --with-libssh2="$P" \
      --with-liblua="$P" --with-liblinear="$P" --with-libdnet=included \
      CFLAGS="-Os" CXXFLAGS="-Os" LDFLAGS="-static -L$P/lib" LIBS="-llinear -lssl -lcrypto -lz -latomic -lm" &&
  make -j"$J" && make install DESTDIR="$ROOT" ) >> "$LOG" 2>&1

$HOST-strip -o "$W/nmap-armhf-static" "$NB/nmap"
$HOST-strip -o "$W/ncat-armhf-static" "$NB/ncat/ncat"
# Data files (service/OS databases, NSE scripts and libraries) as one reproducible archive: share/nmap/...
rm -rf "$ROOT$PREFIX/share/man" "$ROOT$PREFIX/bin"
tar -C "$ROOT$PREFIX" --sort=name --mtime=@$SOURCE_DATE_EPOCH --owner=0 --group=0 --numeric-owner -cf - share |
  gzip -9n > "$W/nmap-data.tar.gz"
file "$W/nmap-armhf-static" "$W/ncat-armhf-static"
sha256sum "$W/nmap-armhf-static" "$W/ncat-armhf-static" "$W/nmap-data.tar.gz"
