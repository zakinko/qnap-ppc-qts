#!/bin/sh
#
# image.sh: tspic for ppc, and a disk for vm.py out of the packages of base.sh
set -eu
apk add -q squashfs-tools e2fsprogs cpio xz qemu-ppc qemu-system-ppc python3
cp /w/pkgs/keys/*.pub /etc/apk/keys/
echo /w/pkgs/main >> /etc/apk/repositories
apk add -q gcc-ppc binutils-ppc
S=/w/picsr R=/w/picroot V=/w/picvm
mkdir -p $V $S/etc/apk $R/etc/apk
for d in $S $R; do
	cp -r /etc/apk/keys $d/etc/apk/
	echo /w/pkgs/main > $d/etc/apk/repositories
done
apk add -q --root $S --initdb --arch ppc --no-scripts musl-dev linux-headers libgcc
apk add -q --root $R --initdb --arch ppc --no-scripts musl busybox
sh pic/build.sh $S $R/usr/sbin/tspic
for a in $(qemu-ppc -L $R $R/bin/busybox --list-full); do
	[ -e "$R/$a" ] || { mkdir -p "$R/${a%/*}"; ln -s /bin/busybox "$R/$a"; }
done
qemu-ppc -cpu 603e -L $R $R/usr/sbin/tspic 2>&1 | head -n 2
rm -rf $R/etc/apk $R/lib/apk
mkdir -p $R/proc $R/sys $R/dev $R/run $R/var $R/disk $R/t $R/etc/init.d $R/etc/pic
cp qts/root/etc/init.d/pic.sh $R/etc/init.d/
cp qts/root/sbin/pic_raw $R/sbin/
cp tests/pic/run $R/t/run
# the one for the test writes down what came, and the real one is run at the end
sed 's/^export PATH=.*/&\necho "$1" >> \/run\/events; [ -e \/run\/b ] || exit 0/' \
    qts/root/etc/pic/event > $R/etc/pic/event
chmod 755 $R/t/run $R/etc/pic/event
I=/w/picird
mkdir -p $I/bin $I/lib $I/dev $I/proc $I/sys $V/d
cp tests/init $I/init
cp $R/bin/busybox $I/bin/
cp -a $R/lib/ld-musl-*.so.1 $R/lib/libc.musl-*.so.1 $I/lib/
for a in sh mount sleep mkdir switch_root; do ln -s busybox $I/bin/$a; done
(cd $I && find . | cpio -o -H newc -R 0:0 2>/dev/null) | xz --check=crc32 > $V/ird.xz
mksquashfs $R $V/d/root.sqsh -comp zstd -all-root -noappend -quiet > /dev/null
truncate -s 64M $V/disk.img
mke2fs -q -t ext4 -d $V/d $V/disk.img
