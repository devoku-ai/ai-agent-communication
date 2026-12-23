#!/usr/bin/env bash
# Runs comms-audit.awk against the sample log and a few edge cases. No network.
cd "$(dirname "$0")/.." || exit 1
pass=0; fail=0
ok()  { pass=$((pass+1)); echo "ok   $1"; }
bad() { fail=$((fail+1)); echo "FAIL $1"; }
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT

awk -f comms-audit.awk examples/messages.tsv > "$tmp/out.txt"
diff -q "$tmp/out.txt" tests/expected.txt > /dev/null && ok "sample log matches expected report" || bad "sample log matches expected report"

awk -f comms-audit.awk -v wait=60 examples/messages.tsv | grep -q "late answer" \
  && bad "wait=60 hides the 50 minute reply" || ok "wait=60 hides the 50 minute reply"

awk -f comms-audit.awk -v roster=writer,data,checker,analyst examples/messages.tsv | grep -q "unknown recipient |" \
  && bad "roster override accepts analyst" || ok "roster override accepts analyst"

awk -f comms-audit.awk -v strict=1 examples/messages.tsv > /dev/null; [ $? -eq 1 ] \
  && ok "strict=1 exits 1 when flags exist" || bad "strict=1 exits 1 when flags exist"

printf 'time\tfrom\tto\tkind\tthread\ttext\n2026-12-21 08:00\ta\tb\tshout\tt1\thi\n' > "$tmp/badkind.tsv"
awk -f comms-audit.awk "$tmp/badkind.tsv" > /dev/null 2> "$tmp/err.txt"; code=$?
[ $code -eq 2 ] && grep -q "kind must be" "$tmp/err.txt" && ok "bad kind exits 2" || bad "bad kind exits 2"

printf 'time\tfrom\tto\tkind\tthread\ttext\n2026-12-21 08:00\ta\tb\task\tt1\thi\n2026-12-21 08:05\tb\ta\tanswer\tt1\tyes\n' > "$tmp/clean.tsv"
awk -f comms-audit.awk -v strict=1 "$tmp/clean.tsv" > /dev/null; [ $? -eq 0 ] \
  && ok "clean log exits 0 even with strict=1" || bad "clean log exits 0 even with strict=1"

echo "$pass passed, $fail failed"
[ "$fail" -eq 0 ]
