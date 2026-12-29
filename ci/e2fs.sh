#!/bin/sh
#
# e2fs.sh: e2fsck and mke2fs for ppc, from the source of aports, into /w/e2fs
set -eu
sh ci/setup.sh
echo /w/pkgs/main >> /etc/apk/repositories
apk add -q gcc-ppc binutils-ppc
T=powerpc-alpine-linux-musl
S=/w/e2sr
mkdir -p $S/etc/apk /w/e2fs
cp -r /etc/apk/keys $S/etc/apk/
echo /w/pkgs/main > $S/etc/apk/repositories
apk add -q --root $S --initdb --arch ppc --no-scripts musl-dev linux-headers libgcc
su b -c 'cd /w/aports/main/e2fsprogs && abuild fetch verify unpack prepare' \
    > /w/e2fs.log 2>&1 || { tail -n 40 /w/e2fs.log; exit 1; }
cd /w/aports/main/e2fsprogs/src/e2fsprogs-*/
chown -R 0:0 .
# musl has lseek64 as a macro, which configure does not see; off_t has 64 bits
{ ac_cv_func_lseek64=yes ./configure --build="$(gcc -dumpmachine)" --host=$T --disable-nls \
    --enable-libuuid --enable-libblkid --disable-fuse2fs --disable-debugfs \
    --disable-imager --disable-resizer --disable-defrag --disable-uuidd \
    --disable-tdb --without-libarchive BUILD_CC=gcc \
    CC="$T-gcc --sysroot=$S" AR=$T-ar RANLIB=$T-ranlib STRIP=$T-strip LD=$T-ld \
    CFLAGS="-Os -D_LARGEFILE64_SOURCE -ffunction-sections -fdata-sections -fstack-protector-strong" \
    LDFLAGS="-Wl,--gc-sections" && make -j"$(nproc)" libs &&
    make -j"$(nproc)" -C e2fsck e2fsck && make -j"$(nproc)" -C misc mke2fs mke2fs.conf; } \
    >> /w/e2fs.log 2>&1 || { tail -n 60 /w/e2fs.log; exit 1; }
$T-strip -o /w/e2fs/e2fsck e2fsck/e2fsck
$T-strip -o /w/e2fs/mke2fs misc/mke2fs
cp misc/mke2fs.conf /w/e2fs/
$T-objdump -p /w/e2fs/e2fsck /w/e2fs/mke2fs | grep NEEDED
ls -l /w/e2fs
