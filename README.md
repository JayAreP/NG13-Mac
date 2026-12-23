# NG13 for Mac

A menu bar app that runs a Logitech G13 on macOS without Logitech software. The Windows version is at [NG13](https://github.com/JayAreP/NG13).

![Keys page](screenshots/keys.png)

## Install

You need an Apple Silicon Mac on macOS 13 or later.

1. Download the dmg from [Releases](https://github.com/JayAreP/NG13-Mac/releases/latest) and drag NG13 to Applications.
2. Open it. macOS blocks it the first time because it isn't notarized. Go to System Settings, Privacy & Security, and click Open Anyway.
3. Allow Input Monitoring so it can read the G13, and Accessibility so it can send keys.

If macOS still won't open it, run this:

```sh
xattr -dr com.apple.quarantine /Applications/NG13.app
```

macOS ties those two permissions to the exact build. After an update, remove NG13 from both lists and add it again.

## What it does

- Binds any G key, thumb button, LCD button or stick direction to a keystroke, mouse button or macro
- Three banks on M1, M2 and M3, each with its own keys and backlight color
- Press modes: hold, tap, repeat and toggle
- Macro recording, played once, while held or on toggle
- The stick as keys or a mouse
- A clock, CPU or memory on the LCD
- Keys that change the bank, the LCD screen or the backlight

![Stick page](screenshots/stick.png)

![Profiles page](screenshots/profiles.png)

## What's missing next to Windows

- Profiles don't switch with the app in front yet. You pick them by hand.
- No Xbox mode for the stick. There's no ViGEmBus on macOS.
- No FPS on the LCD.

## Files

Settings and the log are in `~/Library/Application Support/NG13`. A `config.json` from the Windows version loads here. Ctrl, Alt and Win become Control, Option and Command.

## Build

You need the Xcode command line tools.

```sh
SIGN_ID=- ./build.sh
```

The app lands in `dist`. `SIGN_ID=-` signs it without a certificate. If you have an Apple Development certificate, leave that off and the permissions will survive rebuilds.

The dmg in Releases is built from this repo by the workflow in `.github/workflows`.

`probe/probe.swift` is what I used to check what the G13 sends over USB on a Mac.

NG13 isn't made or endorsed by Logitech. The G13 and Logitech names belong to them.
