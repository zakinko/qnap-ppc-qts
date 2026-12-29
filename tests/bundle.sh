#!/bin/sh
#
# bundle.sh: what image.sh made, with a QEMU that needs nothing of the machine
# it runs on, as one archive.  For a test at home with files that have no place
# here.

set -eu
H=/w/host
mkdir -p $H/etc/apk
cp -r /etc/apk/keys $H/etc/apk/
cp /w/pkgs/keys/*.pub $H/etc/apk/keys/
{ cat /etc/apk/repositories; echo /w/pkgs/main; } > $H/etc/apk/repositories
apk add -q --root $H --initdb --no-scripts --no-cache musl busybox coreutils \
    qemu-system-ppc qemu-ppc samba-client curl e2fsprogs squashfs-tools \
    cpio xz binutils-ppc openssh-client-default dropbear
for a in sh awk grep sed tar; do
	[ -e $H/bin/$a ] || ln -s busybox $H/bin/$a
done
rm -f /w/root/etc/test-password
tar czf /w/bundle.tgz -C /w host root kernel/vm e2fs
ls -l /w/bundle.tgz
sha256sum /w/bundle.tgz
