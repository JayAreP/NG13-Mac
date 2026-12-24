# NG13 for Mac

Menu bar app that runs a Logitech G13 on macOS. There's also a [Windows version](https://github.com/JayAreP/NG13).

![Keys page](screenshots/keys.png)

## Install

Needs Apple Silicon and macOS 13 or later.

1. Get the dmg from [Releases](https://github.com/JayAreP/NG13-Mac/releases/latest) and drag NG13 to Applications.
2. Open it and allow Input Monitoring and Accessibility.

After an update, remove NG13 from both permission lists and add it again.

## Features

- Bind any key or stick direction to a keystroke, mouse button or macro
- Three banks, each with its own backlight color
- Stick as keys or a mouse
- Clock, CPU or memory on the LCD
- Loads a `config.json` from the Windows version

Profile switching, Xbox mode and FPS are Windows only for now.

![Stick page](screenshots/stick.png)

![Profiles page](screenshots/profiles.png)

## Build

Needs the Xcode command line tools.

```sh
SIGN_ID=- ./build.sh
```

Not made by Logitech.
