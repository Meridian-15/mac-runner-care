#!/bin/bash
# The same on a real Mac, with the real disk, the real launchctl and a runner made up for it. Everything lies in one
# folder, and is gone afterwards. Run it on a Mac where a service called actions.runner.try doesn't exist.
set -uo pipefail
here="$(cd "$(dirname "$0")/.." && pwd -P)"
if [ "${1:-}" = --stop ]; then launchctl bootout "user/$(id -u)/$2" 2>/dev/null; launchctl bootout "gui/$(id -u)/$2" 2>/dev/null; exit 0; fi
box="$(mktemp -d "$here/try.XXXXXX")"
label="actions.runner.try.$$"
export HOME="$box"
gone() { launchctl bootout "gui/$(id -u)/$label" 2>/dev/null; launchctl bootout "user/$(id -u)/$label" 2>/dev/null; }
trap 'gone; rm -rf "${box:?}"' EXIT
bad=0
check() { if [ "$2" = "$3" ]; then echo "ok      $1"; else echo "NOT OK  $1: expected \"$3\", got \"$2\""; bad=1; fi; }
# Is it alive? It writes a line every second.
beats() { local a b; a="$(cat "$box/runner/beat" 2>/dev/null | wc -l)"; sleep 2.5; b="$(cat "$box/runner/beat" 2>/dev/null | wc -l)"; if [ "$b" -gt "$a" ]; then echo yes; else echo no; fi; }

# As GitHub's svc.sh writes it (actions.runner.plist.template, read on December 27, 2026)
mkdir -p "$box/Library/LaunchAgents" "$box/Library/Logs/$label" "$box/runner"
printf '#!/bin/bash\necho $$ > %s/pid\nwhile :; do date >> %s/beat; sleep 1; done\n' "$box/runner" "$box/runner" > "$box/runner/runsvc.sh"; chmod +x "$box/runner/runsvc.sh"; touch "$box/runner/.runner"
cat > "$box/Library/LaunchAgents/$label.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict><key>Label</key><string>$label</string><key>ProgramArguments</key><array><string>$box/runner/runsvc.sh</string></array>
<key>UserName</key><string>$(id -un)</string><key>WorkingDirectory</key><string>$box/runner</string><key>RunAtLoad</key><true/>
<key>StandardOutPath</key><string>$box/Library/Logs/$label/stdout.log</string><key>StandardErrorPath</key><string>$box/Library/Logs/$label/stderr.log</string>
<key>EnvironmentVariables</key><dict><key>ACTIONS_RUNNER_SVC</key><string>1</string></dict><key>ProcessType</key><string>Interactive</string><key>SessionCreate</key><true/></dict></plist>
PLIST

D="$box/Library/Developer/Xcode/DerivedData"; mkdir -p "$D/Old/Build" "$D/New/Build"
dd if=/dev/zero of="$D/Old/Build/big" bs=1048576 count=64 2>/dev/null; touch "$D/New/Build/small"
touch -t 202601010000 "$D/Old/Build/big" "$D/Old/Build" "$D/Old"

"$here/mac-runner-care" start
check "it starts a runner that isn't loaded, as after a restart" "$(beats)" yes
kill -9 "$(cat "$box/runner/pid")"; sleep 1
check "a runner that crashed stays down on its own" "$(beats)" no
"$here/mac-runner-care" start
check "it starts it again" "$(beats)" yes
"$here/mac-runner-care" clean --below 99999
check "the old build folder is gone, the new one isn't" "$(ls "$D")" New
if [ "${1:-}" = --stay ]; then # to see from outside that it outlives this ssh session. Stop it with: real.sh --stop <its name>
  trap - EXIT; echo "$label $box"
fi
exit "$bad"
