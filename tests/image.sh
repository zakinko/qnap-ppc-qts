#!/bin/sh
#
# image.sh: the disk and the two initramfs for the test, in /w/vm.  Takes the
# packages of base.sh, what extra.sh and glibc.sh made, and the kernel for QEMU.

set -eu
apk add -q squashfs-tools e2fsprogs cpio xz binutils qemu-ppc build-base
cp /w/pkgs/keys/*.pub /etc/apk/keys/
echo /w/pkgs/main >> /etc/apk/repositories
apk add -q gcc-ppc binutils-ppc
T=powerpc-alpine-linux-musl
S=/w/sr2
R=/w/root
V=/w/vm
mkdir -p $V $S/etc/apk $R/etc/apk
for d in $S $R; do
	cp -r /etc/apk/keys $d/etc/apk/
	echo /w/pkgs/main > $d/etc/apk/repositories
done
apk add -q --root $S --initdb --arch ppc --no-scripts musl-dev linux-headers zlib-dev libgcc
apk add -q --root $R --initdb --arch ppc --no-scripts musl busybox \
    busybox-extras openssl dropbear zlib libgcc
for a in $(qemu-ppc -L $R $R/bin/busybox --list-full); do
	[ -e "$R/$a" ] || { mkdir -p "$R/${a%/*}"; ln -s /bin/busybox "$R/$a"; }
done
[ -e $R/usr/sbin/inetd ] || ln -s /bin/busybox-extras $R/usr/sbin/inetd
# the database of apk is not for the memory of this test
mkdir -p /w/apkdb
for d in etc/apk lib/apk usr/lib/apk; do
	[ ! -d $R/$d ] || mv $R/$d "/w/apkdb/$(echo $d | tr / -)"
done
mkdir -p $R/proc $R/sys $R/dev $R/run $R/var $R/disk $R/new $R/root

echo "== base, unpacked and packed"
du -sk $R
mksquashfs $R $V/base.sqsh -comp xz -all-root -noappend -quiet > /dev/null
ls -l $V/base.sqsh

$T-gcc --sysroot=$S -Os tests/instr.c -o $R/usr/bin/instr
echo "== with qemu-ppc, as a 603e"
Q="qemu-ppc -cpu 603e -L $R"
$Q $R/bin/busybox uname -m
echo abc | $Q $R/bin/busybox sha256sum
echo abc | $Q $R/usr/bin/openssl sha256
$Q $R/usr/bin/openssl version
$Q $R/usr/sbin/dropbear -V 2>&1
$Q $R/usr/bin/instr
sh pic/build.sh $S $R/usr/sbin/tspic
[ ! -d /w/e2fs ] || cp /w/e2fs/e2fsck $R/sbin/e2fsck
cp -a tests/root/. $R/
chown -R 0:0 $R/t $R/etc
head -c 9 /dev/urandom | base64 > $R/etc/test-password
chmod 600 $R/etc/test-password
cp $R/etc/test-password $V/password

# what goes to the flash: enough to start from the disk
mkdir -p /w/ird/bin /w/ird/lib /w/ird/dev /w/ird/proc /w/ird/sys
cp tests/init /w/ird/init
cp $R/bin/busybox /w/ird/bin/
cp -a $R/lib/ld-musl-*.so.1 $R/lib/libc.musl-*.so.1 /w/ird/lib/
for a in sh mount sleep mkdir switch_root; do ln -s busybox /w/ird/bin/$a; done
pack()
{
	(cd "$1" && find . $3 | cpio -o -H newc -R 0:0 2>/dev/null) |
	    xz --check=crc32 --lzma2=preset=9e,dict=1MiB > "$2"
}
pack /w/ird $V/ird.xz ""
# and enough to repair the disk from the network: the whole base
echo "== rescue: busybox, dropbear and openssl"
pack $R $V/rescue.xz "-path ./t -prune -o -path ./etc/test-password -prune -o -path ./usr/bin/instr -prune -o -print"
# the same root in the memory
ln -s t/run $R/init
pack $R $V/ram.xz ""
rm $R/init
ls -l $V

[ ! -d /w/extra ] || cp -a /w/extra/. $R/
# the names of ksmbd.tools are absolute links, which extra.sh takes for dead
if [ -e $R/usr/libexec/ksmbd.tools ]; then
	for n in mountd adduser addshare control; do
		ln -sf ../libexec/ksmbd.tools $R/usr/sbin/ksmbd.$n
	done
	ls -l $R/usr/libexec $R/usr/sbin/ksmbd.*
fi
mkdir -p $R/lib/modules $R/glibc
cp -a /w/kernel/vm/lib/modules/. $R/lib/modules/
cp -a /w/glibc/. $R/glibc/
for o in Os O2; do
	src=/w/db-$o/dropbear-2026.95
	mkdir -p /w/db-$o
	tar xf /w/dropbear-2026.95.tar.bz2 -C /w/db-$o
	echo '#define DROPBEAR_SVR_PASSWORD_AUTH 0' > $src/localoptions.h
	(cd $src && ./configure --host=$T --disable-zlib --disable-lastlog \
	    --disable-utmp --disable-wtmp --disable-pututline \
	    CC="$T-gcc --sysroot=$S" CFLAGS=-$o &&
	    make PROGRAMS=dropbear) > /w/db.log 2>&1 ||
	    { tail -n 30 /w/db.log; exit 1; }
	n=$R/glibc/dropbear-musl
	[ $o = Os ] || n=$n-O2
	$T-strip -o $n $src/dropbear
	$T-size $n
done
mkdir -p $R/opt
sh tests/scan.sh $R/bin $R/lib $R/usr $R/opt

mkdir -p /w/disk/share
chown 1000:1000 /w/disk/share
mksquashfs $R /w/disk/root.sqsh -comp zstd -b 128K -noappend -quiet > /dev/null
ls -l /w/disk/root.sqsh
truncate -s 400M $V/disk.img
mke2fs -q -t ext4 -d /w/disk $V/disk.img
