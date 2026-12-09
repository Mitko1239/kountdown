# Kountdown

Kountdown is a KDE Plasma 6 countdown widget for tracking a duration or a
specific date and time.

![Kountdown preview](.github/kountdown_preview.png)

## Features

- Multiple countdowns in a single widget, each running independently
- Duration countdowns with start, pause/resume, stop, and restart
- Date/time countdowns that run on their own until the target is reached
- Custom timer names
- Compact panel representation showing a pinned timer, and an expanded popup
  listing every timer with its own controls
- Optional seconds in the panel
- Desktop notification when a timer finishes
- Optional configurable completion sound
- Context-menu actions for starting, stopping, restarting, and copying the
  pinned timer, plus stopping all timers
- Quick target adjustment by one hour or one minute

## Requirements

- KDE Plasma 6
- `kpackagetool6` to install the widget
- `plasmoidviewer` for development previews

## Installation

From the repository directory:

```bash
kpackagetool6 --type Plasma/Applet --install package
```

Add **Kountdown** to a panel or the desktop using Plasma's widget chooser.

To update an existing installation after changing the source:

```bash
./upgrade.sh
```

The upgrade script installs the package and restarts Plasma Shell when its
user service is available.

## Development

Run both the horizontal panel preview and the expanded preview:

```bash
./preview.sh
```

Stop both preview windows with `Ctrl+C`.

## Configuration

Open the widget settings to configure:

- The list of timers: add, remove, reorder, and choose which one is shown in
  the panel
- Each timer's name, countdown type, target, and duration
- Whether seconds are shown in the panel
- Completion notifications
- Completion sound and sound file path

The default completion sound is:

```text
/usr/share/sounds/ocean/stereo/alarm-clock-elapsed.oga
```

## Upgrading from 1.x

On first load, version 2 moves the single timer from 1.x (including a running
countdown) into the new timer list as its first, pinned timer.

## License

GPL-3.0-or-later
