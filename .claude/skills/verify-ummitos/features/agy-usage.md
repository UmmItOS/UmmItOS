# Antigravity usage card

A desktop card with `agy usage`'s 5-hour and weekly limits per model group. Code: `services/AgyUsage.qml`, `desktop/AgyCard.qml`, `desktop/UsageMeter.qml`.

The stack's fake HOME is not signed in, so put a stub `agy` first on `PATH` before `up.sh`:

```sh
S=/tmp/vu-agy; mkdir -p $S/bin
cat > $S/bin/agy <<'STUB'
#!/bin/sh
echo '{"status":"SUCCESS","command":{"data":{"groups":[{"name":"Gemini Models","buckets":[{"window":"weekly","remaining_fraction":0.25,"reset_time":"2027-01-01T00:00:00Z"},{"window":"5h","remaining_fraction":1}]},{"name":"Claude and GPT models","buckets":[{"window":"weekly","remaining_fraction":1},{"window":"5h","remaining_fraction":1}]}]}}}'
STUB
chmod +x $S/bin/agy
PATH=$S/bin:$PATH .claude/skills/verify-ummitos/scripts/up.sh
```

Switch it on with the desktop right-click menu or Settings, Misc (`agy=1` in `desktop.conf`, read once at start). Expect 0% and 75%. A stub that writes to stderr and runs `exit 1` shows the amber sign-in note; after a good read the bars and their date stay above it. Restart the stack's qs under `bwrap --dev-bind / / --ro-bind /dev/null /usr/bin/agy` without the stub on `PATH` for "You don't have Antigravity." The switch is at (893, 698) at 1920×1080.
