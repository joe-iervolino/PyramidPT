<img src="PyramidTrainer/Assets.xcassets/AppIcon.appiconset/AppIcon.png" width="96" alt="Pyramid PT app icon">

# Pyramid PT

[![Build and test](https://github.com/joe-iervolino/PyramidPT/actions/workflows/ci.yml/badge.svg)](https://github.com/joe-iervolino/PyramidPT/actions/workflows/ci.yml)

A simple pyramid workout timer and tracker for iPhone that saves to Apple Health and works on the lock screen and in the Dynamic Island.

<!-- Screenshots coming soon -->

## Features

- **Pyramid sets:** up, down, or up & down (1-2-3-2-1). Rest after each step grows with the step: step level × rest per step. No rest after the last step.
- **Lock screen and Dynamic Island:** a Live Activity shows the step or the rest countdown, with **Complete step** and **Skip rest** buttons that work without unlocking.
- **Keeps running when locked:** each pyramid runs as an Apple Health workout, so the timer and countdown keep going in your pocket.
- **3-2-1 countdown:** one short clip at the end of each rest. Plays with the ringer switch off, over your music.
- **Saved workouts:** history with totals; edit or delete any workout. Optionally saved to Apple Health.

## Requirements

- iPhone with iOS 26 or later
- Xcode 26.6 or later
- An Apple Developer account to run it on a device (Apple Health needs one)

## Build it yourself

1. Create `Config/Signing.local.xcconfig` with your own values:
   ```
   DEVELOPMENT_TEAM = ABCDE12345
   BUNDLE_ID_PREFIX = com.yourname
   ```
   Your team ID is in Xcode → Settings → Accounts. This file is git-ignored.
2. Open `PyramidTrainer.xcodeproj`, pick your iPhone, and press Run. Tests: ⌘U.

The simulator works without step 1.

## Privacy

Nothing leaves your phone. There's no network code, analytics or account. Workouts are stored on the device, and copied to Apple Health only if you allow it.

## Known limits

- iOS doesn't let an app pause other apps' audio while the phone is locked, so the countdown plays over your music instead.
- Only reps are tracked: no heart rate or calories.

## About

A personal project, shared as-is. I may or may not respond to issues or feature requests as time allows.

## License

[MIT](LICENSE)
