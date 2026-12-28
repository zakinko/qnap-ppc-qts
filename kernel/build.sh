#!/bin/sh
#
# build.sh W: the kernels, on Debian or Ubuntu with gcc-powerpc-linux-gnu.
# They end in W/kernel, with the modules and a table of the sizes.

set -eu
here=$(cd "$(dirname "$0")" && pwd)
w=$1
read -r v sum < "$here/version"
export ARCH=powerpc CROSS_COMPILE=powerpc-linux-gnu- \
    KBUILD_BUILD_USER=ci KBUILD_BUILD_HOST=ci

mkdir -p "$w/kernel"
cd "$w"
curl -sSfo linux.tar.xz "https://cdn.kernel.org/pub/linux/kernel/v${v%%.*}.x/linux-$v.tar.xz"
echo "$sum  linux.tar.xz" | sha256sum -c
tar xf linux.tar.xz
cd "linux-$v"
b=arch/powerpc/boot
p=arch/powerpc/platforms/embedded6xx
for i in "$here"/patches/*.patch; do
	patch -p1 -F0 < "$i"
done
cp "$here/src/qnapts.c" $p/
cp "$here/src/mpc8241-ts101.dts" $b/dts/
cat >> $p/Kconfig <<'K'

config QNAP_TS101
	bool "QNAP TS-101 and TS-201"
	depends on EMBEDDED6xx
	select MPIC
	select FSL_SOC
	select PPC_UDBG_16550 if SERIAL_8250
	select FORCE_PCI
	select MPC10X_BRIDGE
K
echo 'obj-$(CONFIG_QNAP_TS101)	+= qnapts.o' >> $p/Makefile
sed -i 's/^src-plat-\$(CONFIG_EMBEDDED6xx) += /&cuboot-824x.c simpleboot.c /
/^image-\$(CONFIG_STORCENTER)/a image-$(CONFIG_QNAP_TS101)	+= cuImage.mpc8241-ts101 simpleImage.mpc8241-ts101' $b/Makefile
# U-Boot knows gzip only, and with that the kernel does not fit the 2 MB that it
# has in the flash: let the wrapper unpack xz
sed -i '/^    \*-mpc824\*)$/i\    *-mpc8241-ts101)\n        platformo=$object/cuboot-824x.o\n        compression=.xz\n        ;;' $b/wrapper
grep -A 3 'mpc8241-ts101' $b/wrapper

for k in ts101 vm; do
	o=../build-$k
	cat "$here/common.config" "$here/$k.config" > "../$k.frag"
	make -s O="$o" KCONFIG_ALLCONFIG="$PWD/../$k.frag" allnoconfig
	echo "== $k: asked for, and not there"
	grep '=[ym]$' "../$k.frag" | grep -vxFf "$o/.config" || true
	# what allnoconfig switched off although it is on by default
	make -s O="$o.def" KCONFIG_ALLCONFIG="$PWD/../$k.frag" alldefconfig
	echo "== $k: on by default, and not here"
	grep '=[ym]$' "$o.def/.config" | grep -vxFf "$o/.config" | tr '\n' ' '
	echo
	make -s O="$o" -j"$(nproc)" vmlinux modules
	make -s O="$o" -j"$(nproc)" zImage
	make -s O="$o" INSTALL_MOD_PATH="$w/kernel/$k" INSTALL_MOD_STRIP=1 \
	    modules_install
	rm -f "$w/kernel/$k"/lib/modules/*/build
	powerpc-linux-gnu-strip -o "$w/kernel/$k/vmlinux" "$o/vmlinux"
	cp "$o/.config" "$w/kernel/$k/config"
	cp "$o/System.map" "$w/kernel/$k/"
	powerpc-linux-gnu-size "$o/vmlinux"
	du -sk "$w/kernel/$k/lib/modules"
done
cp ../build-ts101/$b/cuImage.mpc8241-ts101 ../build-ts101/$b/simpleImage.mpc8241-ts101 "$w/kernel/ts101/"
cp ../build-vm/$b/zImage.chrp "$w/kernel/vm/"
size=$(stat -c %s "$w/kernel/ts101/cuImage.mpc8241-ts101")
[ "$size" -le 2097152 ] || { echo "cuImage: $size does not fit" >&2; exit 1; }
ls -l ../build-ts101/$b/*Image* "$w"/kernel/*/vmlinux
xz -9e --check=crc32 --powerpc --lzma2=dict=8M -kc "$w/kernel/ts101/vmlinux" | wc -c
find "$w/kernel/ts101" -name '*.ko' -size +60k -exec ls -s {} + | sort -rn | head -20
