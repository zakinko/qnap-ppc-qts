#!/bin/sh
#
# smb.sh: ksmbd in the place of Samba 3.0.  The programs of QNAP write smb.conf
# and call this.

export PATH=/usr/sbin:/usr/bin:/sbin:/bin
conf=/etc/config/smb.conf
out=/etc/ksmbd/ksmbd.conf
db=/etc/config/ksmbdpwd.db

make_conf()
{
	umask 077
	mkdir -p /etc/ksmbd
	[ -e $db ] || : > $db
	# this must not change under a reader, nor by two at once
	ksmbd-conf /etc/passwd /etc/group $db $conf > $out.$$ && mv $out.$$ $out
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
	inotifyd /usr/sbin/ksmbd-watch /etc/config:wy &
	echo "Starting SMB services: ksmbd."
}
stop()
{
	killall inotifyd 2>/dev/null
	ksmbd.control -s > /dev/null 2>&1
	echo "Shutting down SMB services: ksmbd."
}
[ -f $conf ] || exit 0
make_conf
case $1 in
start) start ;;
reload) ksmbd.control -r > /dev/null ;;
stop) stop ;;
restart) stop; sleep 1; start ;;
*) echo "Usage: smb.sh {start|stop|restart|reload}"; exit 1 ;;
esac
