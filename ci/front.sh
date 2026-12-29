#!/bin/sh
#
# front.sh: lighttpd for ppc, the https in front of the server of the pages,
# from the source of aports, into /w/front.  It has the TLS of OpenSSL and of
# Mbed TLS, one module for each, so that both can be measured.
set -eu
top=$PWD
sh ci/setup.sh
echo /w/pkgs/main >> /etc/apk/repositories
apk add -q gcc-ppc g++-ppc binutils-ppc cmake samurai
T=powerpc-alpine-linux-musl
S=/w/frsr
D=/w/front
rm -rf /w/frsr /w/front
mkdir -p $S/etc/apk $D/usr/lib/lighttpd $D/usr/sbin
cp -r /etc/apk/keys $S/etc/apk/
echo /w/pkgs/main > $S/etc/apk/repositories
apk add -q --root $S --initdb --arch ppc --no-scripts musl-dev linux-headers \
    libgcc openssl-dev
F="-Os -ffunction-sections -fdata-sections -fstack-protector-strong -fstack-clash-protection"

# src PACKAGE: fetch, check, unpack and patch; then go to the source
src()
{
	su b -c "cd /w/aports/$1 && abuild fetch verify unpack prepare" \
	    > /w/front.log 2>&1 || { tail -n 40 /w/front.log; exit 1; }
	cd /w/aports/$1/src/"${1##*/}"-*/
	chown -R 0:0 .
}

src main/mbedtls
{ cmake -B build -G Ninja -DCMAKE_SYSTEM_NAME=Linux \
    -DCMAKE_SYSTEM_PROCESSOR=ppc -DCMAKE_SYSROOT=$S \
    -DCMAKE_C_COMPILER=$T-gcc -DCMAKE_BUILD_TYPE=None -DCMAKE_C_FLAGS="$F" \
    -DCMAKE_SHARED_LINKER_FLAGS=-Wl,--gc-sections \
    -DCMAKE_INSTALL_PREFIX=/usr -DCMAKE_INSTALL_LIBDIR=lib \
    -DUSE_SHARED_MBEDTLS_LIBRARY=ON -DUSE_STATIC_MBEDTLS_LIBRARY=OFF \
    -DENABLE_TESTING=OFF -DENABLE_PROGRAMS=OFF &&
    cmake --build build && DESTDIR=$S cmake --install build; } \
    > /w/front.log 2>&1 || { tail -n 60 /w/front.log; exit 1; }

src main/lighttpd
ls
{ { [ -e configure ] || autoreconf -fi; } && ./configure --build="$(gcc -dumpmachine)" --host=$T --prefix=/usr \
    --libdir=/usr/lib/lighttpd --disable-static --with-openssl \
    --with-mbedtls --without-pcre2 --without-zlib --without-zstd \
    --without-brotli --without-bzip2 CC="$T-gcc --sysroot=$S" AR=$T-ar \
    RANLIB=$T-ranlib STRIP=$T-strip LD=$T-ld CFLAGS="$F" \
    LDFLAGS="-Wl,--as-needed,--gc-sections" && make -j"$(nproc)" &&
    make DESTDIR=$S install; } > /w/front.log 2>&1 ||
    { tail -n 60 /w/front.log; exit 1; }
for f in usr/sbin/lighttpd $(cd $S && ls usr/lib/lighttpd/mod_*.so); do
	$T-strip -o "$D/$f" "$S/$f"
done
for f in $S/usr/lib/libmbed*.so.* $S/usr/lib/libtfpsa*.so.*; do
	if [ -L "$f" ]; then
		cp -a "$f" $D/usr/lib/
	else
		$T-strip -o "$D/usr/lib/${f##*/}" "$f"
	fi
done
cd "$top"
find $D -type f -exec ls -l {} + | awk '{ print $5, $9 }'
$T-objdump -p $D/usr/sbin/lighttpd $D/usr/lib/lighttpd/mod_openssl.so \
    $D/usr/lib/lighttpd/mod_mbedtls.so | grep NEEDED
