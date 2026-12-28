# Mac runner care

A Mac that builds day and night fills up, and one day the runner doesn't come back after a restart. This script looks after both. It's for a Mac of your own that builds for GitHub Actions. One file, no packages, no sudo, MIT.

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

## What it does

| | |
| --- | --- |
| `mac-runner-care look` | Shows all of the above. Changes nothing |
| `mac-runner-care clean` | If less than 30 GB is free: lists what goes, then deletes it, until 60 GB are free |
| `mac-runner-care start` | Starts GitHub's runner again if it isn't running |
| `mac-runner-care every-hour on` | Does both once an hour, and right after you sign in. `off` stops that |

Other limits: `--below 50 --until 100 --days 7`. A build folder counts as old when nothing was written to it for three days, or as many as you say.

## What it deletes, and what it never does

**Only what a tool makes again by itself,** in this order, and only until there's enough space:

1. Xcode's compiled files (DerivedData) that nobody touched for three days
2. Projects in the runner's own folder that no build used for 14 days, and the runner's old logs
3. Swift packages, CocoaPods and iPhone debugging files older than 30 days
4. Simulators that can't start anymore, and simulator systems nobody used for 30 days. Apple's own tool, `simctl`, deletes those

**Never:** archives, certificates, keychains, your projects, anything behind a link, or anything outside of those folders. It deletes nothing while a build is running, and stops if one starts.

There's no undo. The next build after a cleanup takes longer, because it compiles everything again.

## Why a runner stays down

GitHub's service for the Mac starts the runner when someone signs in. If the runner crashes later, nothing starts it again. And after a restart, nobody is signed in until someone types a password. `look` tells you which of these applies to your Mac, and gives you the line that changes it.

`start` also works over ssh when nobody is signed in on the screen. The runner then runs without one. That's enough to compile, but a build that needs the simulator may want someone signed in.

One thing no script can do: with FileVault on, a Mac waits for a password after every restart.

## What leaves your Mac

Nothing. `mac-runner-care` sends nothing home, collects no telemetry, and makes no network requests. It only reads local disk usage, launchd services, and Xcode folders on the Mac you run it on. The full script is at [github.com/Meridian-15/mac-runner-care](https://github.com/Meridian-15/mac-runner-care).

## What was tried, and what wasn't

On December 27, 2026:

- **On an old Intel Mac with macOS 14.8.3,** over ssh, nobody signed in on the screen: it started a made-up runner that wasn't loaded, started it again after a crash, and deleted an old build folder while the new one stayed. Almost five minutes after the last ssh session had ended, the runner was still going.
- **On the same Mac,** the service that `every-hour on` writes, set to every 20 seconds and to a limit of 0 GB: it ran three times in 50 seconds, and deleted nothing, as it should.
- **On a Mac with macOS 27.0.1 and Xcode 27.3:** `look`.
- **Not yet tried for real:** `every-hour on` with someone signed in on the screen, deleting simulators, and a whole restart with GitHub's real runner. The tests go through the first two with stand-ins.

```sh
test/run.sh     # in a made-up home folder, a few seconds
test/real.sh    # the real disk and a made-up service, in one folder that's gone afterwards
```

---

Made by [Roomier](https://roomier.dev/?from=github), Meridian 15 Ltd., Calgary, Canada. We rent out [a whole Mac mini M6 in Calgary that nobody else is on](https://roomier.dev/mac/order?for=day&from=github) to people who are tired of the queue: US$15 a day, US$59 a week or US$139 a month, and you only pay for the days you had it. It has 12 cores, 16 GB of memory and 245 GB of disk (130 GB free). You're a standard user on it, without `sudo`. This works just as well without one. Something wrong? hello@roomier.dev

[MIT License](LICENSE). It comes without a warranty, so run `look` first. We're not affiliated with Apple or GitHub. Mac, macOS and Xcode are trademarks of Apple Inc. GitHub is a trademark of GitHub, Inc.
