#!/bin/sh
#
# glibc.sh W: dropbear with glibc, on Ubuntu, to compare with that of musl

set -eu
w=$1
v=2026.95
T=powerpc-linux-gnu
mkdir -p "$w/glibc/lib"
cd "$w"
curl -sSfO https://matt.ucc.asn.au/dropbear/releases/dropbear-$v.tar.bz2
echo "b1a911cdcc17b9c0f3e0ea75430f2e3a96a1ce25cef830fa6b48e7a717f822d2ebec53420f0ee34342f62cb3e81cf0dd59712bfe8c32111101b52a4bc3bcfa3a  dropbear-$v.tar.bz2" |
    sha512sum -c
tar xf dropbear-$v.tar.bz2
cd dropbear-$v
# the libcrypt for ppc is not in Ubuntu; image.sh leaves it out as well
echo '#define DROPBEAR_SVR_PASSWORD_AUTH 0' > localoptions.h
{ ./configure --host=$T --disable-zlib --disable-lastlog --disable-utmp \
    --disable-wtmp --disable-pututline CFLAGS=-Os && make PROGRAMS=dropbear; } \
    > ../glibc.log 2>&1 || { tail -n 40 ../glibc.log; exit 1; }
$T-strip -o "$w/glibc/dropbear" dropbear
for l in ld.so.1 libc.so.6; do
	f=$(find /usr/$T/lib /usr/lib/$T /lib/$T -name $l 2>/dev/null | head -n 1)
	[ -z "$f" ] || cp -L "$f" "$w/glibc/lib/"
done
$T-size dropbear
ls -l "$w/glibc" "$w/glibc/lib"
