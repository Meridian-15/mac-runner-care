# mac-runner-care: self-hosted Mac runner cleanup for GitHub Actions

A self-hosted Mac that runs GitHub Actions builds fills its disk with Xcode DerivedData, old runner workspaces, package caches, and dead simulators. One day the disk hits zero, or the runner stops coming back after a restart.

`mac-runner-care` handles both. Use it as a GitHub Action step on your self-hosted macOS runner, or as a single-file bash script on the Mac itself. No packages, no `sudo`, MIT.

## Use as a GitHub Action (cleanup step)

Add one step at the end of a workflow running on your self-hosted macOS runner:

```yaml
      - name: Clean self-hosted Mac runner
        if: always()
        uses: Meridian-15/mac-runner-care@v1
        with:
          mode: clean   # or "look" for a read-only report
          below: 30     # only clean when free space drops below 30 GB
          until: 60     # stop once 60 GB are free
          days: 3       # DerivedData older than 3 days
```

Inside a GitHub Actions job, the action passes `--in-job`. It ignores the current job's own `Runner.Worker` and never touches `$GITHUB_WORKSPACE`, while still skipping cleanup if `xcodebuild`, `swift-build`, or another `Runner.Worker` is running on the same Mac. Outputs: `free-before-gb` and `free-after-gb`.

| Input | Default | What it does |
| --- | --- | --- |
| `mode` | `clean` | `clean` frees space below the threshold; `look` prints a read-only report |
| `below` | `30` | Start cleaning only when free disk space is below this many GB |
| `until` | `60` | Stop cleaning as soon as this many GB are free |
| `days` | `3` | Delete Xcode DerivedData folders untouched for at least this many days |

## Use on the Mac directly (CLI and hourly launchd)

```sh
curl -fLO https://raw.githubusercontent.com/Meridian-15/mac-runner-care/v1/mac-runner-care
chmod +x mac-runner-care
./mac-runner-care look
```

`look` changes nothing. It shows what fills the disk and what would stop your builds:

```text
Disk
  21.4 GB free. Cleaning starts below 30 GB and stops at 60 GB.

What could go
     6.2 GB  ~/Library/Developer/Xcode/DerivedData/App-ejxqzv
             compiled files, Xcode makes them again
     1.9 GB  ~/actions-runner/_work/old-project
             a project no build used for 14 days, the next one checks it out again
  8.1 GB in all.
  3 simulators whose iOS isn't installed anymore. They can't start.
  Not touched: 4.0 GB in ~/Library/Developer/Xcode/Archives. You need those to read crash reports.

What stops builds
  !!   actions.runner.acme-app.mini isn't running. Start it: mac-runner-care start
  ok   It never falls asleep.
  !!   It stays off after a power cut: sudo pmset -a autorestart 1
  !!   After a restart, someone has to sign in. System Settings, Users & Groups, automatic login changes that.
```

That's an example. Yours has your own folders in it.

| Command | What it does |
| --- | --- |
| `mac-runner-care look` | Shows free space, cleanup candidates, and runner health. Changes nothing |
| `mac-runner-care clean` | If less than 30 GB is free: lists what goes, then deletes it until 60 GB are free |
| `mac-runner-care start` | Starts GitHub's runner again if it isn't running |
| `mac-runner-care every-hour on` | Installs a LaunchAgent that runs `clean` and `start` once an hour and at login (`off` removes it) |

Custom limits: `--below 50 --until 100 --days 7`. Add `--in-job` when running from inside a CI job.

## What it deletes, and what it never does

**Only what a tool makes again by itself,** in this order, and only until there's enough space:

1. Xcode DerivedData folders untouched for 3 days (or `--days`)
2. Runner `_work` project folders unused for 14 days (never `_work/_*` or `$GITHUB_WORKSPACE`), and runner `_diag` logs older than 14 days
3. Swift Package Manager repositories, CocoaPods caches, and `iOS DeviceSupport` older than 30 days
4. Unavailable simulators and simulator runtimes unused for 30 days, deleted through Apple's `xcrun simctl`

**Never:** Xcode Archives, certificates, keychains, your projects, symlinks, `$GITHUB_WORKSPACE`, or anything outside those folders. Outside `--in-job`, it deletes nothing while any `Runner.Worker`, `xcodebuild`, or `swift-build` is running, and stops mid-run if a build starts.

There's no undo. The next build after a cleanup takes longer because Xcode recompiles from scratch.

## Why a self-hosted Mac runner stays down

GitHub's `svc.sh` installs a LaunchAgent that starts when someone signs in on the screen. If the runner crashes later, nothing restarts it. After a reboot, nobody is signed in until someone types a password. `look` checks sleep, `autorestart`, auto-login, FileVault, automatic macOS updates, and Xcode first-launch status, and prints the exact fix for each.

`start` also works over SSH when nobody is signed in on the screen. The runner starts in the background session, which is enough to compile, though simulator tests may need a GUI login. With FileVault enabled, macOS always requires a password after a reboot.

## What leaves your Mac

Nothing. `mac-runner-care` sends nothing home, collects no telemetry, and makes no network requests. It only reads local disk usage, `launchd` services, and Xcode folders on the Mac it runs on.

## Tests

```sh
test/run.sh     # isolated fake HOME with stubbed disk, launchctl, and simctl, runs in seconds
test/real.sh    # real disk and a temporary test service, cleaned up afterwards
```

**Tried for real:** on macOS 14.8.3 (Intel, over SSH, nobody signed in on the screen) it started a runner again after a crash and deleted an old build folder while the new one stayed. On macOS 27.0.1 with Xcode 27.3: `look`. On every push, the action cleans one of GitHub's own Macs from inside a job: an old DerivedData folder has to go, a new one and the checkout have to stay.

**Not tried for real yet:** `every-hour on` with someone signed in on the screen, deleting simulators, and a whole restart with GitHub's own runner. The tests go through the first two with stand-ins.

---

Made by [Roomier](https://roomier.dev/?from=github), Meridian 15 Ltd., Calgary, Canada. Need a [dedicated Mac mini for private GitHub Actions runners](https://roomier.dev/mac/mac-mini-as-a-github-runner?from=github) without waiting in the [GitHub Actions macOS queue](https://roomier.dev/mac/github-actions-macos-queued?from=github) ([live runner queue status](https://roomier.dev/mac/github-macos-runners?from=github))? We rent a whole Mac mini M6 in Calgary (12 cores, 16 GB of memory, 245 GB of disk with 130 GB free, standard user without `sudo`; Xcode 27.3, the iPhone simulator, CocoaPods, fastlane, Flutter, Capacitor, archiving and temporary-keychain signing all work without `sudo`, no Apple account needed to build) for [US$139 a month](https://roomier.dev/mac/order?for=month&from=github) (compared with Bookingmac M4 at $140/month or [Scaleway M4-S at €169/month](https://roomier.dev/mac/scaleway-mac-mini-out-of-stock?from=github) as of January 1, 2027; [live availability across 45 cloud Mac providers](https://roomier.dev/mac/available-now?from=github)), or try one for [US$15 a day](https://roomier.dev/mac/order?for=day&from=github) or US$59 a week, with no upfront ID check; cancel any day and pay only for the days you had it. Day and week rentals end on their own. Monthly rentals renew until you cancel. When a rental ends, Roomier deletes your user account, files, apps and disk keys. macOS retains application names in a system log that cannot be erased. The next renter may see those names. Paid orders receive an automatic full refund if not delivered within 24 hours. Listed on [SuperCI](https://superci.dev/benchmarks/prices), [SaaSHub](https://www.saashub.com/roomier-dev), and [AgentDrawer](https://agentdrawer.com/tools/roomier/). In [one night's timed run across three open iOS apps](https://roomier.dev/mac/mac-mini-m6-vs-github-macos-runner?from=github), the same script took 3 min 9 s on our M6 vs 35 min 9 s on GitHub's standard 3-core macOS runner (18 s median, 17 to 20 s, vs 189 s three-run median on `xcode-27`: 139, 189, and 210 s, with a fourth traced run at 129 s, for a clean NetNewsWire build; GitHub's Macs stay free for public repos). This tool works on any Mac without renting from us. Issues or questions: hello@roomier.dev.

[MIT License](LICENSE). Provided without warranty, so run `look` first. Not affiliated with Apple or GitHub. Mac, macOS, and Xcode are trademarks of Apple Inc. GitHub is a trademark of GitHub, Inc.
