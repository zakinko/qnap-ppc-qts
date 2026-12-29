#!/bin/sh
#
# compose.sh IRD EXT ROOT: put the management programs of the firmware 1.2.1 of
# QNAP into ROOT, the base system for ppc.  IRD and EXT are the unpacked
# initrd.boot and rootfs_ext.tgz.  This is for the machine of the owner of the
# NAS: what comes out holds files of QNAP, and is not to be given to others.
#
# The programs are for uClibc 0.9.27, which nothing else can stand in for, so
# its loader and libraries come too, in a directory of their own.  The servers
# of 2006 (Samba, Apache, ProFTPD, BitTornado, rsync) stay out.

set -eu
ird=$1
ext=$2
root=$3
top=$(cd "$(dirname "$0")" && pwd)
q=$root/usr/lib/qts

mkdir -p "$q" "$root/etc" "$root/usr/local/sbin" "$root/share" "$root/mnt"
cp -a "$ird"/lib/lib*.so* "$q/"
rm -f "$q"/libssl* "$q"/libnss_win* "$q"/libthread_db* "$q"/libdb*
cp -a "$ird"/lib/ld-uClibc* "$root/lib/"
cp -a "$ext"/usr/lib/libuLinux_* "$q/"
echo /usr/lib/qts > "$root/etc/ld.so.conf"

# the pages, and the server that has the login for them
cp -a "$ext/home" "$root/"
rm -rf "$root/home/httpd/cgi-bin/hwtest" "$root/home/httpd/Qdownload" \
    "$root/home/httpd/cgi-bin/Qdownload" "$root/home/Qhttpd" \
    "$root/home/httpd/cgi-bin/Qmultimedia" "$root/home/httpd/Qmultimedia" \
    "$root/home/httpd/console.cgi"
# The file manager has a link to /share below the pages, and the server gives
# what is behind it to everyone who has a login, whoever may use the share.
rm -rf "$root/home/httpd/cgi-bin/filemanager" "$root/home/httpd/Qfilemanager"
# These put all settings back, and with them a password that is known to all.
rm -rf "$root/home/httpd/cgi-bin/reset_all" "$root/home/httpd/cgi-bin/tools.cgi"
# left behind by those who made the firmware
rm -rf "$root/home/httpd/cgi-bin/data/inc/CVS"
# a password with $(...) in it is run by the CGI as root: look at the input first
(cd "$root/home/httpd" && find . -name '*.cgi' -type f) | while read -r f; do
	mkdir -p "$q/cgi/${f%/*}"
	mv "$root/home/httpd/$f" "$q/cgi/$f"
	ln -s /usr/lib/qts/guard "$root/home/httpd/$f"
done
cp -a "$ext/usr/local/sbin/thttpd" "$root/usr/local/sbin/"

# the tools behind the pages; what busybox and Alpine have is not taken
for f in addshare bcclient check_hds_size check_flash cnt_phy_nic daemon_mgr \
    eth_util gen_hostname get_sg_info get_time getcfg hd_util hdsuspend \
    http_link init_nas_cache init_nic initsem \
    ldconfig nasutil nic_getinfo report_log setcfg smbtools write_log; do
	[ ! -L "$ird/sbin/$f" ] && [ ! -e "$ird/sbin/$f" ] ||
	    { rm -f "$root/sbin/$f"; cp -a "$ird/sbin/$f" "$root/sbin/"; }
done

# The disk has the root on it, and a page can format it with these.  A new disk
# is made by nas-setup in the rescue system.
for f in fdisk mke2fs mkfs.ext2 mkfs.vfat mkfs.minix mkfs.reiser mkfs.btrfs \
    mkdosfs mkswap; do
	rm -f "$root/sbin/$f" "$root/usr/sbin/$f" "$root/bin/$f" "$root/usr/bin/$f"
done

# their busybox has options for the password that others do not have
cp -a "$ird/bin/busybox" "$q/busybox"
for f in bin/adduser bin/addgroup bin/deluser bin/delgroup usr/bin/passwd; do
	rm -f "$root/$f" "$root/usr/sbin/${f##*/}" "$root/usr/bin/${f##*/}" \
	    "$root/sbin/${f##*/}"
	ln -s /usr/lib/qts/busybox "$root/$f"
done
ln -sf /usr/lib/qts/account "$root/bin/adduser"
ln -sf /usr/lib/qts/account "$root/usr/bin/passwd"

# the settings
cp -a "$ird/etc/default_config" "$root/etc/"
rm -rf "$root/etc/config"
cp -a "$ird/etc/default_config" "$root/etc/config"
# the passwords of both are known to all: nas-password sets the one that is used
sed -i -e 's/^guest:[^:]*:/guest:!:/' -e 's/^administrator:[^:]*:/administrator:!:/' "$root/etc/default_config/shadow" \
    "$root/etc/config/shadow"
# and so are those of SMB, which nothing reads any more
: > "$root/etc/config/smbpasswd"
: > "$root/etc/default_config/smbpasswd"
for f in passwd group shadow; do
	rm -f "$root/etc/$f"
	ln -s "config/$f" "$root/etc/$f"
done
mkdir -p "$root/etc/logs" "$root/etc/init.d"
ln -sf config/smb.conf "$root/etc/smb.conf"
ln -sf /run/resolv.conf "$root/etc/resolv.conf"
echo /bin/sh > "$root/etc/shells"
cp -a "$ird"/etc/init.d/thttpd.sh "$root/etc/init.d/"
# any file that may be executed was a CGI
sed -i "s/-c '\*\*\.\*'/-c '**.cgi'/" "$root/etc/init.d/thttpd.sh"
grep -q -- "-c '\*\*\.cgi'" "$root/etc/init.d/thttpd.sh"

# the empty directories that they expect
mkdir -p "$root/share/external" "$root/mnt/HDA_ROOT" "$root/mnt/ext" \
    "$root/mnt/update" "$root/tmp"
for d in $(cd "$ird/share" && echo HD?_DATA external/sd?); do
	mkdir -p "$root/share/$d"
done

# what is ours in the place of theirs
rm -f "$root/sbin/halt"
cp -a "$top/root/." "$root/"
chown 0:0 "$root"
chown -R 0:0 "$root/etc" "$root/home" "$root/usr/local" "$q" "$root/sbin"
chmod 600 "$root/etc/config/shadow" "$root/etc/config/smbpasswd" \
    "$root/etc/default_config/shadow" "$root/etc/default_config/smbpasswd"
