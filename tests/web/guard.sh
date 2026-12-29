#!/bin/sh
#
# guard.sh: the check in front of the CGIs, in a container, with a program in
# the place of each CGI that says who it is and what it got
set -eu
g=/usr/lib/qts
mkdir -p $g/cgi/cgi-bin/misc /home/httpd/cgi-bin/misc /etc/config /run
cp qts/root/usr/lib/qts/guard $g/guard
chmod 755 $g/guard
for f in index password logout share security device misc/misc; do
	printf '#!/bin/sh\necho RAN %s "$QUERY_STRING"\n[ "$REQUEST_METHOD" != POST ] || cat\n' $f > $g/cgi/cgi-bin/$f.cgi
	chmod 755 $g/cgi/cgi-bin/$f.cgi
	ln -sf $g/guard /home/httpd/cgi-bin/$f.cgi
done
ln -sf $g/guard /home/httpd/cgi-bin/gone.cgi
printf '%s:x:1:1::/:/bin/sh\n' administrator anna taro x > /etc/config/passwd
printf 'administrators:x:0:administrator,anna\neveryone:x:100:taro,administrators\nx:x:5:taro\n' > /etc/config/group
bad=0
# t NAME WANT USER CGI QUERY [BODY [TYPE [LENGTH]]]
t()
{
	d=/home/httpd/cgi-bin/$4
	m=GET
	[ $# -lt 6 ] || m=POST
	out=$(cd "${d%/*}" && printf '%s' "${6:-}" | env -i PATH=/usr/bin:/bin \
	    ${3:+"REMOTE_USER=$3"} QUERY_STRING="$5" REQUEST_METHOD=$m \
	    CONTENT_TYPE="${7:-application/x-www-form-urlencoded}" \
	    CONTENT_LENGTH="${8:-$(printf '%s' "${6:-}" | wc -c | tr -d ' ')}" ./"${4##*/}" 2>&1) || :
	case $out in
	*RAN*) r=runs ;;
	*) r=refused ;;
	esac
	if [ $r = "$2" ]; then echo "ok $1"; else echo "NOT OK $1: $out"; bad=1; fi
}
for c in index password logout share security misc/misc; do
	t "nobody $c" refused '' $c.cgi ''
	t "administrator $c" runs administrator $c.cgi ''
	t "a user in the group of the administrators $c" runs anna $c.cgi ''
done
for c in index password logout; do t "a user $c" runs taro $c.cgi ''; done
for c in share security misc/misc; do t "a user $c" refused taro $c.cgi 'function=USER&subfun=MAIN'; done
for u in administrators everyone administrator2 'anna,administrator' '.*' x; do
	t "the user $u" refused "$u" share.cgi ''
done
for u in Taro ADMINISTRATOR nobody taro:x .; do t "index as $u" refused "$u" index.cgi ''; done
t 'the name in the address' refused taro share.cgi 'REMOTE_USER=administrator'
t 'no such page' refused administrator gone.cgi ''
A=administrator
D='function=DEVICE&subfun=SATA_DISK'
t 'the page of the disks' runs $A device.cgi "$D&count=1&counter=12"
t 'the page of the disks by a user' refused taro device.cgi "$D"
for q in SATA_FORMAT= SATA_FORMAT 'SATA_Disk=1' 'count=1;SATA_FORMAT=' 'count=1%26SATA_FORMAT=' SATA_CHECK= '*'; do
	t "disks: $q" refused $A device.cgi "$D&$q"
done
for q in reset_main_ok sr_main_ok; do
	t "$q" refused $A misc/misc.cgi "func=$q&counter=1&RESET=" 'br_type=127'
done
t 'the button to restart' runs $A misc/misc.cgi 'count=1&RESTART=' 'func=restart_main_ok'
t 'disks: a form' refused $A device.cgi "$D" 'SATA_FORMAT='
t 'a plain address' runs $A share.cgi 'function=SHARE&subfun=MAIN&a=x.y/z-1+2'
for q in 'a=%24(id)' 'a=$(id)' 'a=%60id%60' 'a=`id`' 'a=%22' 'a="' "a='" 'a=%27' 'a=%5c' 'a=\' 'a=%0a' 'a=%0Did' 'a=%00' 'a=%' 'a=%2' 'a=%zz' 'a=%2524x' 'a=%7f'; do
	t "address $q" refused $A share.cgi "$q"
	t "form $q" refused $A share.cgi '' "x=1&$q&y=2"
done
t 'a form' runs $A share.cgi '' 'a=1&b=caf%C3%A9&c=x+y'
t 'a form by a user' refused taro share.cgi '' 'a=1'
t 'a file' refused $A misc/misc.cgi '' 'xx' 'multipart/form-data; boundary=x'
t 'a type that is none' refused $A share.cgi '' 'a=1' 'text/plain'
t 'no length' refused $A share.cgi '' 'a=1' application/x-www-form-urlencoded x
t 'too long' refused $A share.cgi '' 'a=1' application/x-www-form-urlencoded 1000000
[ -z "$(ls /run | grep form || :)" ] && echo 'ok nothing is left in /run' || { echo 'NOT OK /run'; bad=1; }
exit $bad
