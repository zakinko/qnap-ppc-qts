# qnap-ppc-qts

QTS with Alpine Linux (musl) in place of its base system, for QNAP models with
a 32-bit PowerPC CPU (Freescale MPC8241). It is not a QNAP product, and QNAP has nothing to do with it.
The architectures are named as Alpine names them.

This is work in progress. There is nothing to install yet.

What all architectures share (the patches for musl and gcompat, the scripts that
put the image together, the tests) is in
[qts-alpine-ci](https://github.com/zakinko/qts-alpine-ci). This repository is for
what only these models need.

No file of QNAP, no image and no key is in here. The tests download the official
firmware from QNAP and throw it away after the run.

## Models

| Model | Memory |
|---|---|
| TS-101 | 64 MB |
| TS-201 | 128 MB |

Not started yet. Alpine has no packages for this architecture.

## Licence

BSD, see [LICENSE](LICENSE).
