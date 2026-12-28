#!/bin/sh
#
# extra.sh: Samba, and ksmbd-tools with GLib, for the comparison of the SMB
# servers.  The sources are those of aports, patched and checked by abuild; the
# configuration is as small as a file server allows.  Takes the toolchain of
# base.sh, and installs to /w/extra.

set -eu
sh ci/setup.sh
echo /w/pkgs/main >> /etc/apk/repositories
apk add -q gcc-ppc g++-ppc binutils-ppc meson samurai rpcgen \
    perl-parse-yapp python3-dev gettext-dev py3-packaging glib-dev cmake \
    py3-setuptools
T=powerpc-alpine-linux-musl
S=/w/sr
D=/w/extra
rm -rf /w/sr /w/extra
mkdir -p $S/etc/apk $D
cp -r /etc/apk/keys $S/etc/apk/
echo /w/pkgs/main > $S/etc/apk/repositories
apk add -q --root $S --initdb --arch ppc --no-scripts musl-dev \
    linux-headers zlib-dev libgcc libstdc++ openssl-dev
apk add -q --root $S --arch ppc --no-scripts libatomic || ls /w/pkgs/main/*
export CC="$T-gcc --sysroot=$S" CXX="$T-g++ --sysroot=$S" AR=$T-ar \
    RANLIB=$T-ranlib STRIP=$T-strip NM=$T-nm LD=$T-ld \
    CFLAGS="-Os -fstack-clash-protection" \
    CXXFLAGS="-Os -fstack-clash-protection" LDFLAGS="-Wl,--as-needed,-O1" \
    PKG_CONFIG_SYSROOT_DIR=$S PKG_CONFIG_LIBDIR=$S/usr/lib/pkgconfig
export MAKEFLAGS="-j$(nproc)"
cat > /w/cross.ini <<X
[binaries]
c = ['$T-gcc', '--sysroot=$S']
cpp = ['$T-g++', '--sysroot=$S']
ar = '$T-ar'
strip = '$T-strip'
pkg-config = 'pkg-config'
exe_wrapper = ['qemu-ppc', '-cpu', '603e', '-L', '$S']
[properties]
sys_root = '$S'
pkg_config_libdir = '$S/usr/lib/pkgconfig'
[host_machine]
system = 'linux'
cpu_family = 'ppc'
cpu = 'ppc'
endian = 'big'
X

# src PACKAGE: fetch, check, unpack and patch; then go to the source
src()
{
	su b -c "cd /w/aports/$1 && abuild fetch verify unpack prepare" \
	    > /w/src.log 2>&1 || { tail -n 40 /w/src.log; exit 1; }
	d=$(su b -c "cd /w/aports/$1 && . ./APKBUILD >/dev/null 2>&1; echo \${builddir:-\$pkgname-\$pkgver}")
	d=/w/aports/$1/src/${d##*/}
	chown -R 0:0 "$d"
	cd "$d"
}
# conf ARGUMENTS: configure, make, install to the sysroot
conf()
{
	log=/w/$(basename "$PWD").log
	{ ./configure --build="$(gcc -dumpmachine)" --host=$T --prefix=/usr \
	    --sysconfdir=/etc --localstatedir=/var --disable-static "$@" &&
	    make && make DESTDIR=$S install; } > "$log" 2>&1 ||
	    { tail -n 60 "$log"; exit 1; }
	find $S/usr/lib -name '*.la' -delete
	echo "ok $(basename "$PWD")"
}
mes()
{
	log=/w/$(basename "$PWD").log
	{ env -u CC -u CXX -u AR -u STRIP -u LD meson setup --cross-file \
	    /w/cross.ini --prefix=/usr --buildtype=plain "$@" . out &&
	    ninja -C out && DESTDIR=$S ninja -C out install; } \
	    > "$log" 2>&1 || { tail -n 60 "$log"; exit 1; }
	echo "ok $(basename "$PWD")"
}

src main/libffi; conf --disable-docs
src main/pcre2; conf --disable-pcre2test-libreadline
src main/glib
mes -Dman-pages=disabled -Dlibmount=disabled -Dtests=false -Dselinux=disabled \
    -Dintrospection=disabled -Dnls=disabled -Dglib_debug=disabled \
    -Dxattr=false -Dsysprof=disabled -Ddtrace=disabled -Dsystemtap=disabled
src main/libnl3; conf --disable-cli
src community/ksmbd-tools; conf --with-rundir=/run

src main/gmp; conf --enable-assembly=no
src main/nettle; conf --disable-documentation --disable-openssl
src main/libtasn1; conf --disable-doc
src main/libunistring; conf
src main/gnutls
conf --disable-doc --disable-tests --disable-tools --disable-cxx \
    --disable-nls --disable-ktls --without-p11-kit --without-idn \
    --without-brotli --without-zstd --without-tpm2 --without-tpm

src main/samba
printf '%s\n' '#!/bin/sh' "exec qemu-ppc -cpu 603e -L $S \"\$@\"" > /w/run
chmod 755 /w/run
unset LD
# the build also starts programs that it has just made: let the kernel find
# qemu-ppc for them, and let them find the libraries for ppc
[ -e /proc/sys/fs/binfmt_misc/register ] ||
    mount -t binfmt_misc binfmt_misc /proc/sys/fs/binfmt_misc
[ -e /proc/sys/fs/binfmt_misc/qemu-ppc ] || printf '%s' \
    ':qemu-ppc:M::\x7fELF\x01\x02\x01\x00\x00\x00\x00\x00\x00\x00\x00\x00\x00\x02\x00\x14:\xff\xff\xff\xff\xff\xff\xff\x00\xff\xff\xff\xff\xff\xff\xff\xff\xff\xfe\xff\xff:/usr/bin/qemu-ppc:F' \
    > /proc/sys/fs/binfmt_misc/register
ln -sf $S/lib/ld-musl-powerpc.so.1 /lib/ld-musl-powerpc.so.1
echo $S/lib:$S/usr/lib > /etc/ld-musl-powerpc.path
for kind in shared static; do
	one=
	[ $kind = shared ] || one="--nonshared-binary=smbd/smbd"
	{ ./configure --cross-compile --hostcc=gcc --cross-execute=/w/run \
	    --prefix=/opt/samba-$kind --sysconfdir=/etc \
	    --with-configdir=/etc/samba --localstatedir=/var \
	    --with-privatedir=/var/lib/samba/private --with-piddir=/run \
	    --bundled-libraries=ALL --disable-python --without-ad-dc \
	    --without-ads --without-ldap --without-acl-support --without-pam \
	    --without-json --without-libarchive --without-gettext \
	    --without-gpgme --without-ldb-lmdb --without-systemd \
	    --without-winexe --without-winbind --without-utmp --without-quotas \
	    --disable-cups --disable-iprint --disable-avahi \
	    --disable-spotlight --disable-glusterfs --disable-cephfs \
	    --disable-fault-handling --with-shared-modules='!vfs_snapper' $one &&
	    make && make DESTDIR=$D install; } > /w/samba-$kind.log 2>&1 ||
	    { tail -n 80 /w/samba-$kind.log; exit 1; }
	echo "ok samba $kind"
	rm -rf "${D:?}/opt/samba-$kind/include" "${D:?}/opt/samba-$kind/share" \
	    "${D:?}/opt/samba-$kind/lib/pkgconfig"
done

mkdir -p $D/usr/lib $D/usr/sbin $D/usr/libexec
cp -a $S/usr/lib/*.so.* $D/usr/lib/
for f in $S/usr/sbin/ksmbd* $S/usr/libexec/ksmbd*; do
	[ ! -e "$f" ] || cp -a "$f" "$D${f#$S}"
done
# those that the packages have already
rm -f $D/usr/lib/libssl* $D/usr/lib/libcrypto* $D/usr/lib/libz.*
find $D -type f | while read -r f; do
	case $(file -b "$f") in ELF*) $T-strip "$f" || true ;; esac
done
$T-gcc --sysroot=$S -Os -static -o $D/usr/sbin/anon "$OLDPWD/tests/anon.c" 2>/dev/null ||
    $T-gcc --sysroot=$S -Os -static -o $D/usr/sbin/anon /src/tests/anon.c
du -sk $D/* $D/opt/*
