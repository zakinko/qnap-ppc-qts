# Who may see what

- `guard.sh` runs the check in front of the CGIs, with programs of its own behind it.
- `audit.py` asks a server for everything, as nobody, as a user and as the
  administrator. `plant.sh` puts a word in the guest that must never come back.
- `selftest.py` shows that `audit.py` finds holes when there are some.

The `web` workflow runs the first and the last. The server and the pages are files
of QNAP, so the rest is for the machine of the owner. Make the root with
`qts/compose.sh`, start it, and then:

```
(cd ROOT/home/httpd && find . \( -type d -printf '%p/\n' \) -o -printf '%p\n') > tree
ssh administrator@nas sh -s < tests/web/plant.sh
python3 tests/web/audit.py nas 6000 tree administrator:PASSWORD taro:PASSWORD
```
