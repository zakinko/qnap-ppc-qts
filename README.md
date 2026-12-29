# qnap-ppc-qts

QTS with Alpine Linux (musl) in place of its base system, for QNAP models with
a 32-bit PowerPC CPU (Freescale MPC8241). It is not a QNAP product, and QNAP has nothing to do with it.
The architectures are named as Alpine names them.

This is work in progress. There is nothing to install yet.

What all architectures share (the patches for musl and gcompat, the scripts that
put the image together, the tests) is in
[qts-alpine-ci](https://github.com/zakinko/qts-alpine-ci). This repository is for
what only these models need.

No file of QNAP, no image and no key is in here. Nothing of QNAP
is downloaded: QNAP offers no firmware for these models any more.

## Models

| Model | Memory |
|---|---|
| TS-101 | 64 MB |
| TS-201 | 128 MB |

Neither has been tried on the real machine yet.

## What is there

Alpine has no packages for this architecture, so `ci/` builds a small base from
its sources: musl, busybox, dropbear and OpenSSL, and for a comparison Samba and
ksmbd-tools. `kernel/` has Linux 6.18 with a board and a device tree for the
TS-101. It fits the 2 MB that U-Boot starts it from.

QEMU has no MPC8241. The tests start the same choice of kernel on a pegasos2 with
64 MB, measure the memory, and use the SMB servers from outside. The programs of
the base also run on the 603e of qemu-ppc, and all of them are searched for
instructions that a 603e does not have.

The workflows are started by hand: `base`, `extra` and `kernel` leave what they
build in the cache, `test` uses it, and `look` shows how far a kernel comes.

## Licence

BSD, see [LICENSE](LICENSE).
