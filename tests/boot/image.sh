#!/bin/sh
#
# image.sh: the root and the initrd for vm.py, out of what tests/image.sh and
# ci/e2fs.sh made, with new keys
set -eu
apk add -q squashfs-tools cpio xz openssh-client-default dropbear \
    qemu-system-ppc samba-client python3
cp /w/pkgs/keys/*.pub /etc/apk/keys/
echo /w/pkgs/main >> /etc/apk/repositories
apk add -q binutils-ppc
K=/w/boot/keys R=/w/boot/r
mkdir -p $K $R
[ -e /w/boot/key ] || ssh-keygen -q -t ed25519 -N '' -f /w/boot/key
[ -e /w/boot/otherkey ] || ssh-keygen -q -t ed25519 -N '' -f /w/boot/otherkey
cp /w/boot/key.pub $K/authorized_keys
[ -e $K/hostkey ] || dropbearkey -t ed25519 -f $K/hostkey > /dev/null
mkdir -p /w/boot/nokeys
if sh boot/initrd.sh /w/root /w/e2fs /w/boot/nokeys /w/boot/x.xz; then
	echo "NOT OK an initrd without a key"
	exit 1
fi
sh boot/initrd.sh /w/root /w/e2fs $K /w/boot/ird.xz /w/kernel/vm
[ -e $R/bin ] || cp -a /w/root/. $R/
for f in passwd shadow group; do ln -sf config/$f $R/etc/$f; done
mkdir -p $R/home $R/mnt/HDA_ROOT $R/share/HDA_DATA $R/usr/lib/qts
cp -a tests/boot/stub/. $R/
rm -f $R/sbin/halt
cp -a qts/root/. $R/
ln -sf /bin/busybox $R/usr/lib/qts/busybox
ln -sf /usr/lib/qts/account $R/bin/adduser
ln -sf /usr/lib/qts/account $R/usr/bin/passwd
[ -e $R/usr/sbin/adduser ] && ln -sf /usr/lib/qts/account $R/usr/sbin/adduser
echo /bin/sh > $R/etc/shells
chown -R 0:0 $R/etc $R/sbin $R/usr $R/home
chmod 600 $R/etc/config/shadow
chmod 755 $R/etc/init.d/*.sh $R/sbin/getcfg
mksquashfs $R /w/boot/root.sqsh -comp zstd -b 128K -noappend -quiet > /dev/null
ls -l /w/boot
