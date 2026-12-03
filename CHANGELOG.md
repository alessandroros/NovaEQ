## NovaEQ 1.3.1

- **Noise control with the headset off**: pick Off, Transparency or ANC even while the headset is off. The headset ignores the base's setting when it powers on, so NovaEQ sends your choice as soon as it connects.
- **Other Arctis Nova headsets**: if you plug in a Nova model NovaEQ doesn't support yet (Nova 7, Nova 5, Nova Pro wired…), it says so instead of showing "not connected", and offers a prefilled GitHub issue to ask for support.

## NovaEQ 1.3.0

- **Update check**: NovaEQ tells you when a new version is out, with a download button (or the `brew upgrade` command if you installed with Homebrew). It asks the GitHub API once a day and sends nothing else; you can turn it off in Settings → App.
- **Stable signature**: the app is now signed with a fixed certificate, so macOS keeps the ChatMix audio permission after updates. You'll be asked one last time when you install this version.

## NovaEQ 1.2.0

ChatMix, like SteelSeries Sonar does on Windows.

- **ChatMix**: press the volume dial on the base or the headset to switch it to ChatMix, then turn it to balance game and chat apps. Choose your chat apps in Settings (Discord, Zoom, Teams, Slack, FaceTime, WhatsApp, Telegram… or any other); everything else counts as game audio. Uses macOS audio taps, no driver to install. Needs macOS 14.2 or later; macOS asks once for permission to capture other apps' audio.
- ChatMix levels in the Overview
- The GitHub and Quit buttons in Settings are easier to read
- `novaeq-cli listen` prints every report the base sends

## NovaEQ 1.1.0

A new look, inspired by menu bar monitoring apps, and more of the base station's features.

- Redesigned panel: Overview and Settings tabs, battery bars with a 12-hour history chart, an equalizer drawn as a chart, and a fixed-size window that slides between tabs
- Menu bar widget with noise mode and battery
- Base station presets (Flat, Bass Boost, Focus, Smiley) from the equalizer toolbar; NovaEQ also follows preset changes made on the base knob
- Bluetooth calls setting (off / on / auto) and Bluetooth status
- Base volume and surround status
- Settings are read again every time you open the panel; the refresh button is gone
- New translations for all the above in Italiano, Deutsch, Français, Español
- `novaeq-cli` messages in English

## NovaEQ 1.0.0

First release.

- 10-band custom equalizer applied by the base station, with built-in and user profiles
- Noise control: Off / Transparency / ANC, transparency level
- Sidetone, mic volume, mic mute LED, high gain
- Wireless mode (Speed/Range), auto power off, Bluetooth at power on
- Base station display brightness, dim timer, home screen
- Headset and spare battery in the menu bar
- English, Italiano, Deutsch, Français, Español
- Command line tool `novaeq-cli`

Requires macOS 14 or later. Not notarized: on first launch use System Settings → Privacy & Security → Open Anyway.
