#!/bin/sh
#
# initrd.sh ROOT E2FS KEYS OUT [MODULES]: the initrd for the flash, from the base
# system in ROOT and the programs of ci/e2fs.sh.  KEYS has two files that belong
# to the owner of the NAS, and are nowhere in here:
#
#	authorized_keys	who may come in
#	hostkey		from dropbearkey -t ed25519 -f hostkey
#
# So OUT holds a secret, and is not to be given to others.  There is no other
# way in: no password works by ssh, and there is no login on another port.
set -eu
root=$1 e2=$2 keys=$3 out=$4 mod=${5:-}
top=$(cd "$(dirname "$0")/.." && pwd)
grep -qE '^(ssh-ed25519|ecdsa-sha2-[a-z0-9-]*|ssh-rsa) ' "$keys/authorized_keys" ||
    { echo "initrd.sh: no key of the owner in $keys/authorized_keys" >&2; exit 1; }
[ -s "$keys/hostkey" ] || { echo "initrd.sh: no $keys/hostkey" >&2; exit 1; }
od=powerpc-alpine-linux-musl-objdump
i=$(mktemp -d)
trap 'rm -rf "${i:?}"' EXIT
chmod 755 "$i"
mkdir -p "$i/bin" "$i/sbin" "$i/usr/bin" "$i/usr/sbin" "$i/lib" "$i/dev" \
    "$i/proc" "$i/sys" "$i/run" "$i/tmp" "$i/etc/ssh" "$i/root"
chmod 700 "$i/root" "$i/etc/ssh"
# need FILE: the libraries it asks for
need()
{
	for l in $($od -p "$1" | awk '$1 == "NEEDED" { print $2 }'); do
		[ ! -e "$i/lib/$l" ] || continue
		for d in lib usr/lib; do
			[ -e "$root/$d/$l" ] || continue
			cp -L "$root/$d/$l" "$i/lib/$l"
			need "$root/$d/$l"
			break
		done
		[ -e "$i/lib/$l" ] || { echo "initrd.sh: no $l" >&2; exit 1; }
	done
}
# put FILE NAME: a program, and its libraries
put()
{
	cp -L "$1" "$i/$2"
	need "$1"
}
cp -a "$root"/lib/ld-musl-*.so.1 "$i/lib/"
put "$root/bin/busybox" bin/busybox
put "$root/usr/sbin/dropbear" usr/sbin/dropbear
put "$root/usr/sbin/tspic" usr/sbin/tspic
put "$e2/e2fsck" sbin/e2fsck
put "$e2/mke2fs" sbin/mke2fs
cp "$top/qts/root/sbin/halt" "$i/sbin/"
# the names of busybox that are still free
(cd "$root" && find bin sbin usr/bin usr/sbin -type l) | while read -r l; do
	[ ! -e "$i/$l" ] || continue
	case $(readlink "$root/$l") in
	/bin/busybox) ln -s /bin/busybox "$i/$l" ;;
	esac
done
cp "$e2/mke2fs.conf" "$i/etc/"
cp "$top/boot/init" "$i/init"
cp "$top/boot/rescue/inittab" "$top/boot/rescue/profile" "$i/etc/"
cp "$top/boot/rescue/rescue" "$top/qts/root/sbin/net-up" \
    "$top/qts/root/sbin/net-event" "$i/sbin/"
cp "$top/boot/rescue/nas-setup" "$top/boot/rescue/nas-install" "$i/usr/sbin/"
echo 'root:x:0:0:root:/root:/bin/sh' > "$i/etc/passwd"
echo 'root:x:0:root' > "$i/etc/group"
echo 'root:!:14233:0:99999:7:::' > "$i/etc/shadow"
echo /bin/sh > "$i/etc/shells"
ln -s /run/resolv.conf "$i/etc/resolv.conf"
cp "$keys/authorized_keys" "$keys/hostkey" "$i/etc/ssh/"
chmod 600 "$i/etc/shadow" "$i/etc/ssh/"*
chmod 755 "$i/init" "$i"/sbin/net-* "$i/sbin/rescue" "$i/sbin/halt" "$i"/usr/sbin/nas-*
if [ -n "$mod" ]; then
	v=$(ls "$mod/lib/modules")
	f=$(cd "$mod/lib/modules/$v" && find . -name 'e1000.ko')
	if [ -n "$f" ]; then
		mkdir -p "$i/lib/modules/$v"
		cp "$mod/lib/modules/$v/$f" "$i/lib/modules/$v/"
		echo 'e1000.ko:' > "$i/lib/modules/$v/modules.dep"
	fi
fi
du -sk "$i"
(cd "$i" && find . | cpio -o -H newc -R 0:0 2>/dev/null) |
    xz --check=crc32 --lzma2=preset=9e,dict=1MiB > "$out"
chmod 600 "$out"
s=$(stat -c %s "$out")
echo "initrd $s"
# RootFS1 less the header of U-Boot
[ "$s" -le $((3145728 - 64)) ] || { echo "initrd.sh: too big for the flash" >&2; exit 1; }
