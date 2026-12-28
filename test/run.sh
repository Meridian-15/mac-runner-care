#!/bin/bash
# Tries mac-runner-care in a home folder made up for it, with stand-ins for the disk, Apple's tools and the running build.
# Deletes nothing outside of that folder. A few seconds.
set -uo pipefail
here="$(cd "$(dirname "$0")/.." && pwd -P)"
box="$(mktemp -d "${TMPDIR:-/tmp}/care.XXXXXX")"; box="$(cd "$box" && pwd -P)"
trap 'rm -rf "${box:?}"' EXIT
bad=0
check() { if [ "$2" = "$3" ]; then echo "ok      $1"; else echo "NOT OK  $1: expected \"$3\", got \"$2\""; bad=1; fi; }
there() { if [ -e "$1" ]; then echo yes; else echo no; fi; }

# Stand-ins. Each says what the file of the same name in $box/says holds, and writes down how it was called.
mkdir -p "$box/bin" "$box/says"
stub() { printf '#!/bin/bash\n%s\n' "$2" > "$box/bin/$1"; chmod +x "$box/bin/$1"; }
stub df 'echo header; echo "disk 1 1 $(cat '"$box"'/says/free) 1% /"'
stub du 'printf "%s\t%s\n" 629145 "${@: -1}"' # everything is 600 MB
stub pgrep 'if [ -e '"$box"'/says/pgrep_out ]; then cat '"$box"'/says/pgrep_out; exit 0; fi; if [ -e '"$box"'/says/building ]; then echo 99999; exit 0; fi; exit 1'
stub pmset 'echo " sleep                1 (sleep prevented by caffeinate)"; echo " autorestart          0"'
stub fdesetup 'echo "FileVault is On."'
stub defaults 'exit 1'
stub launchctl 'echo "$*" >> '"$box"'/says/launchctl; case "$1 $2" in "print gui/"*/*) [ -e '"$box"'/says/up ] && echo "state = running" ;; "print gui/"*) exit 0 ;; "print "*) [ -e '"$box"'/says/up2 ] && echo "state = running" ;; "kickstart "*) exit 1 ;; "bootstrap "*) touch '"$box"'/says/up ;; esac'
stub xcrun 'echo "$*" >> '"$box"'/says/xcrun; case "$*" in "--find simctl") ;; "--find "*) exit 1 ;; *"devices unavailable") echo "    iPhone 15 (00000000-0000-0000-0000-000000000001) (Shutdown) (unavailable)" ;; *--dry-run) echo "Would delete iOS 25.0" ;; esac'

fresh() { # a home as it looks after some weeks of builds
  rm -rf "${box:?}/home"; H="$box/home"
  mkdir -p "$H/Library/Developer/Xcode/"{DerivedData/{Old-a,Old-b,New-c},Archives/2026-01-01} "$H/Library/LaunchAgents" "$H/runner/_work/"{idle,busy,_temp} "$H/runner/_diag" "$H/mine"
  touch "$H/runner/.runner" "$H/mine/precious" "$H/Library/Developer/Xcode/Archives/2026-01-01/a"
  ln -s "$H/mine" "$H/Library/Developer/Xcode/DerivedData/Link"
  mkdir -p "$H/Library/Developer/Xcode/DerivedData/New-c/Build/Products"
  find "$H" -exec touch -h -t 202601010000 {} +
  touch "$H/Library/Developer/Xcode/DerivedData/New-c/Build/Products/App" "$H/runner/_work/busy/file" # written to today
  touch -t 202601010000 "$H/Library/Developer/Xcode/DerivedData/New-c" "$H/runner/_work/busy"
  plutil -create xml1 "$H/Library/LaunchAgents/actions.runner.acme-app.mini.plist"
  plutil -insert Label -string actions.runner.acme-app.mini "$H/Library/LaunchAgents/actions.runner.acme-app.mini.plist"
  plutil -insert WorkingDirectory -string "$H/runner" "$H/Library/LaunchAgents/actions.runner.acme-app.mini.plist"
  rm -f "$box/says/up" "$box/says/building" "$box/says/pgrep_out" "$box/says/xcrun" "$box/says/launchctl"
  D="$H/Library/Developer/Xcode/DerivedData"
}
care() { HOME="$H" PATH="$box/bin:$PATH" "$here/mac-runner-care" "$@" 2>&1; }
disk() { echo $(($1 * 1048576)) > "$box/says/free"; }

fresh; disk 20
said="$(care look)"
check "look deletes nothing" "$(there "$D/Old-a")$(there "$D/Old-b")$(there "$H/runner/_work/idle")" yesyesyes
check "look names what's old, and nothing else" "$(grep -c -E '/(Old-a|Old-b|idle)$' <<< "$said")$(grep -c -E '/(New-c|busy|Link|_temp|mine|2026-01-01)$' <<< "$said")" 30
check "look says what stops builds" "$(grep -c -E "isn't running|falls asleep|after a power cut|FileVault is on" <<< "$said")" 4
check "look only asks Apple's tool what it would delete" "$(grep -v -- '--dry-run' "$box/says/xcrun" | grep -c delete)" 0

fresh; disk 40; care clean > /dev/null
check "enough space: everything stays" "$(there "$D/Old-a")$(there "$H/runner/_work/idle")" yesyes

fresh; disk 20; touch "$box/says/building"; care clean > /dev/null
check "a build is running: everything stays" "$(there "$D/Old-a")$(there "$H/runner/_work/idle")" yesyes

fresh; disk 20; said="$(care clean)"
check "little space: what's old goes" "$(there "$D/Old-a")$(there "$D/Old-b")$(there "$H/runner/_work/idle")" nonono
check "what's in use, yours or needed later stays" "$(there "$D/New-c/Build/Products/App")$(there "$H/runner/_work/busy/file")$(there "$H/runner/_work/_temp")$(there "$H/mine/precious")$(there "$H/Library/Developer/Xcode/Archives/2026-01-01/a")" yesyesyesyesyes
check "the list comes before the deleting" "$(grep -n -E 'This goes now|^Done' <<< "$said" | cut -d: -f2 | tr '\n' ' ' | cut -c1-18)" "This goes now Done"
check "Apple's tool takes the dead simulators and the unused systems" "$(grep -c -E '^simctl (delete unavailable|runtime delete --notUsedSinceDays 30)$' "$box/says/xcrun")" 2

fresh; disk 29; care clean --until 30 > /dev/null
check "it stops as soon as there's enough" "$(there "$D/Old-a")$(there "$D/Old-b")$(there "$H/runner/_work/idle")" nonoyes

fresh; said="$(care start)"
check "start brings a stopped runner back" "$(tail -1 <<< "$said")" "actions.runner.acme-app.mini is running again."
touch "$box/says/up2"; care start > /dev/null
check "one with a screen and one without: the second one goes" "$(grep -c "^bootout user/$(id -u)/actions.runner.acme-app.mini$" "$box/says/launchctl")" 1
rm -f "$box/says/up2"
check "start leaves a running one alone" "$(care start)" "actions.runner.acme-app.mini is running."

fresh; care every-hour on --below 50 --until 90 > /dev/null; P="$H/Library/LaunchAgents/mac-runner-care.plist"
check "every-hour on writes a service macOS can read" "$(plutil -lint -s "$P" && echo yes)" yes
check "it runs this script with these limits, once an hour" "$(plutil -extract ProgramArguments json -o - "$P" | tr -d '"[]\\') $(plutil -extract StartInterval raw "$P")" "/bin/bash,$here/mac-runner-care,hourly,--below,50,--until,90,--days,3 3600"
check "and macOS gets it" "$(grep -c "^bootstrap gui/$(id -u) $P$" "$box/says/launchctl")" 1
care every-hour off > /dev/null; check "every-hour off takes it away" "$(there "$P")" no
fresh; disk 20; care hourly > /dev/null
check "once an hour it cleans and starts" "$(there "$D/Old-a")$(there "$box/says/up")" noyes

for words in "" "clean --below" "clean --below x" "clean --everything" "delete"; do
  fresh; disk 1
  # shellcheck disable=SC2086
  care $words > /dev/null
  check "\"$words\" deletes nothing" "$(there "$D/Old-a")" yes
done

# --in-job tests (used by action.yml inside a GitHub Actions step)
fresh; disk 20
# Stub pgrep so Runner.Worker returns our own PID (an ancestor of mac-runner-care)
stub pgrep 'case "$*" in *Runner.Worker*) echo '"$$"' ;; *) exit 1 ;; esac'
GITHUB_WORKSPACE="$H/runner/_work/idle/repo" care clean --in-job > /dev/null
check "--in-job cleans when only our own Runner.Worker runs" "$(there "$D/Old-a")" no
check "--in-job never deletes GITHUB_WORKSPACE" "$(there "$H/runner/_work/idle")" yes

fresh; disk 20
# Another Runner.Worker (not our ancestor) stops cleanup
stub pgrep 'case "$*" in *Runner.Worker*) echo 99998 ;; *) exit 1 ;; esac'
care clean --in-job > /dev/null
check "--in-job skips when another Runner.Worker runs" "$(there "$D/Old-a")" yes

fresh; disk 20
# Active xcodebuild stops cleanup even with --in-job
stub pgrep 'case "$*" in *xcodebuild*) echo 99997 ;; *) exit 1 ;; esac'
care clean --in-job > /dev/null
check "--in-job skips when xcodebuild runs" "$(there "$D/Old-a")" yes

# Validate action.yml exists and references mac-runner-care --in-job
check "action.yml exists and uses --in-job" "$(grep -c -- '--in-job' "$here/action.yml")" 1
exit "$bad"
