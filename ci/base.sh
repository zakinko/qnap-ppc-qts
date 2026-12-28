#!/bin/sh
#
# base.sh [PACKAGE...]: the cross toolchain and the packages of the base system
# for ppc, by bootstrap.sh of aports.  Packages that are in /w/pkgs already are
# not built again.

set -eu
sh ci/setup.sh
[ $# -gt 0 ] || set -- $(cat ci/packages)
cat > /home/b/boot.sh <<'X'
#!/bin/sh
export LANG_ADA=false LANG_OBJC=false LANG_GO=false LANG_FORTRAN=false \
    LANG_D=false LANG_JIT=false
export REPODEST=/w/pkgs CBUILDROOT=/home/b/sysroot-ppc
cd /w/aports/scripts && exec ./bootstrap.sh -k ppc "$@"
X
# one log for each package; only the end of a failed one is shown
for p in fortify-headers linux-headers "$@"; do
	n=${p##*/}
	start=$(date +%s)
	if su b -c "sh /home/b/boot.sh $p" > "/w/$n.log" 2>&1 < /dev/null; then
		echo "ok $p $(($(date +%s) - start))s"
	else
		echo "FAILED $p"
		tail -n 60 "/w/$n.log"
		exit 1
	fi
done
ls -l /w/pkgs/main/ppc
