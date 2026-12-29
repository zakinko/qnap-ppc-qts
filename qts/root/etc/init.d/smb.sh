#!/bin/sh
#
# smb.sh: ksmbd in the place of Samba 3.0.  The programs of QNAP write smb.conf
# and call this.

conf=/etc/config/smb.conf
out=/etc/ksmbd/ksmbd.conf
db=/etc/config/ksmbdpwd.db

make_conf()
{
	umask 077
	mkdir -p /etc/ksmbd
	ksmbd-conf $conf > $out.new && mv $out.new $out
	[ -e $db ] || : > $db
}
start()
{
	if [ "$(/sbin/getcfg Samba Enable -u -d TRUE)" = FALSE ]; then
		echo "Starting SMB Services: disabled."
		return
	fi
	# ksmbd must not be what loads ipv6: both would wait for one lock
	modprobe ipv6 2>/dev/null
	modprobe ksmbd
	ksmbd.mountd -C $out -P $db
	echo "Starting SMB services: ksmbd."
}
stop()
{
	ksmbd.control -s > /dev/null 2>&1
	echo "Shutting down SMB services: ksmbd."
}
[ -f $conf ] || exit 0
make_conf
case $1 in
start) start ;;
stop) stop ;;
restart) stop; sleep 1; start ;;
*) echo "Usage: smb.sh {start|stop|restart}"; exit 1 ;;
esac
