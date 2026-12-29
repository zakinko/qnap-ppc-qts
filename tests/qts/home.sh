#!/bin/sh
#
# home.sh T IRD EXT: the root with the files of QNAP and the initrd, for full.py.
# T is where the archive of the bundle workflow was unpacked, on a PC with Linux;
# IRD and EXT are as for qts/compose.sh.  Nothing that this makes is to leave the
# machine of the owner.
set -eu
T=$(cd "$1" && pwd) ird=$2 ext=$3
top=$(cd "$(dirname "$0")/../.." && pwd)
umask 022
mkdir -p "$T/bin" "$T/w/keys"
# the programs of the archive, with their own libraries
for f in mksquashfs:usr/bin qemu-system-ppc:usr/bin smbclient:usr/bin \
    xz:usr/bin cpio:usr/bin powerpc-alpine-linux-musl-objdump:usr/bin \
    dropbearkey:usr/bin; do
	p=$T/host/${f#*:}/${f%:*}
	[ -e "$p" ] || { echo "home.sh: no $p" >&2; exit 1; }
	printf '#!/bin/sh\nexec %s --library-path %s %s "$@"\n' \
	    "$T/host/lib/ld-musl-x86_64.so.1" \
	    "$T/host/lib:$T/host/usr/lib:$T/host/usr/lib/samba" "$p" > "$T/bin/${f%:*}"
	chmod 755 "$T/bin/${f%:*}"
done
export PATH="$T/bin:$PATH"
cd "$T/w"
for k in key otherkey; do [ -e $k ] || ssh-keygen -q -t ed25519 -N '' -f $k; done
cp key.pub keys/authorized_keys
[ -e keys/hostkey ] || dropbearkey -t ed25519 -f keys/hostkey > /dev/null
sh "$top/boot/initrd.sh" "$T/root" "$T/e2fs" "$T/w/keys" "$T/w/ird.xz" "$T/kernel/vm"
rm -rf "${T:?}/w/r"
mkdir "$T/w/r"
# without what only the tests of the base want
(cd "$T/root" && tar cf - --exclude=./glibc --exclude=./opt --exclude=./t \
    --exclude=./root/.ssh .) | (cd "$T/w/r" && tar xpf -)
sh "$top/qts/compose.sh" "$ird" "$ext" "$T/w/r"
chown -R 0:0 "$T/w/r/root"
rm -f root.sqsh
mksquashfs "$T/w/r" root.sqsh -comp zstd -b 128K -noappend -quiet > /dev/null
(cd "$T/w/r/home/httpd" && find . \( -type d -printf '%p/\n' \) -o -printf '%p\n') > tree
ls -l root.sqsh ird.xz tree
