# qnap-ppc-qts

QNAP の QTS を Alpine Linux の土台で動かす firmware のうち、32 bit の PowerPC (MPC8241) の機種の分。
系統の名前は Alpine の architecture の名前に合わせている。

どの系統にも使う物 (gcompat と musl へのパッチ、Alpine のプログラムを入れる
スクリプト、試験) は qts-alpine に置く。ここに置くのは、この系統だけの物
(機種ごとの設定、カーネル、起動の手順、試験の結果) に限る。

QNAP の file、できたイメージ、鍵は入れない。

## 対象

- TS-101 (RAM 64 MB)、TS-201 (RAM 128 MB)

これから始める。Alpine はこの系統の package を配っていないので、自分で組む。
