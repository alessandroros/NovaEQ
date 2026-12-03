<p align="center">
  <img src="Resources/icon-1024.png" width="128" alt="NovaEQ icon">
</p>

<h1 align="center">NovaEQ — Arctis Nova Pro Wireless equalizer for Mac</h1>

<p align="center">
  A free, open source macOS menu bar app for the <b>SteelSeries Arctis Nova Pro Wireless</b>:<br>
  custom <b>EQ profiles</b>, <b>ANC / transparency</b>, sidetone, mic and base station settings —
  the parts of SteelSeries GG / Sonar that never made it to the Mac.
</p>

<p align="center">
  <a href="https://alessandroros.github.io/NovaEQ/">Website</a> · <a href="#install">Install</a> · <a href="#updating">Update</a> · <a href="#features">Features</a> · <a href="#help-test-other-headsets">Help test</a> · <a href="#build-from-source">Build</a> · <a href="#italiano">Italiano</a>
</p>

<p align="center">
  <img src="docs/images/overview.png" width="360" alt="NovaEQ overview: battery, noise control, 10-band equalizer and EQ profiles for the Arctis Nova Pro Wireless on macOS">
  <img src="docs/images/settings.png" width="360" alt="NovaEQ settings: sidetone, mic volume, wireless mode, Bluetooth and base station display">
</p>

> **Looking for the Arctis Nova Pro equalizer on macOS?** SteelSeries GG on Mac has no custom EQ
> for the Nova Pro Wireless. NovaEQ talks to the base station directly over USB, so your EQ works
> in every app (music, Spotify, Apple Music, YouTube, games) with no virtual audio device.

---

## Features

- **10-band equalizer** (32 Hz – 16 kHz, ±10 dB in 0.5 dB steps), applied live by the base station's own DSP — it works for every app, not just games.
- **Profiles**: built-in presets (Flat, Bass Boost, Music, Voice/Podcast…) plus your own — save, rename, delete, switch with one click.
- **Noise control**: Off / Transparency / ANC, and transparency level.
- **ChatMix**, like Sonar on Windows: press the volume dial to switch it to ChatMix, then turn it to balance game and chat apps (Discord, Zoom, Teams, FaceTime… you pick which). Needs macOS 14.2+.
- **Headset & base settings**: sidetone, mic volume, mic mute LED, high gain, wireless mode (Speed/Range), auto power off, Bluetooth at power on, base display brightness, dim timer and home screen.
- **Status**: headset battery, spare battery in the base, mic mute — in the menu bar and in the panel.
- Stays in sync when you change things from the base station knob.
- Localized in English, Italiano, Deutsch, Français, Español.
- Tells you when a new version is out (Settings → App; Homebrew installs get the `brew upgrade` command).
- No drivers, no background services, no tracking. Just USB HID (and Core Audio for ChatMix). The only network request is a once-a-day anonymous check of the latest release on the GitHub API, which you can turn off in Settings.

Supported devices: Arctis Nova Pro Wireless (`1038:12E0`), Nova Pro Wireless X (`1038:12E5`, `1038:225D`). Requires macOS 14 Sonoma or later, Apple Silicon or Intel.

Other Arctis Nova models (Nova Pro wired, Nova Pro Omni, Elite, 7, 5, 4, 3) use different protocols and are not supported yet: NovaEQ recognizes them and offers to open a prefilled GitHub issue. See [Help test other headsets](#help-test-other-headsets).

## Install

### Homebrew

```bash
brew tap alessandroros/novaeq https://github.com/alessandroros/NovaEQ
brew trust alessandroros/novaeq
brew install --cask novaeq
```

`brew trust` is required by recent Homebrew versions for any third-party tap.

Update with `brew upgrade --cask novaeq`.

### Manual

Download `NovaEQ-x.y.z.zip` from the [latest release](https://github.com/alessandroros/NovaEQ/releases/latest), unzip it and move `NovaEQ.app` to `Applications`.

> [!IMPORTANT]
> NovaEQ is open source but **not notarized by Apple** (that requires a paid developer account).
> The first time you open it, macOS will refuse: open **System Settings → Privacy & Security** and click **Open Anyway**.
> You need to do this once for every new version.

## Updating

NovaEQ checks GitHub once a day and tells you when a new version is out: a blue ⬇ appears next to
*NovaEQ* at the top of the panel, and **Settings → App** shows the new version with a button.
Your EQ profiles, chat apps and settings are kept: they are stored outside the app.

### With Homebrew

```bash
brew upgrade --cask novaeq
```

(The button in NovaEQ copies this command for you.) Homebrew quits NovaEQ before replacing it: open it again
afterwards, and click **Open Anyway** as described below if macOS blocks the new version.

### Manual

1. Quit NovaEQ: **Settings → Quit NovaEQ**.
2. Click **Download** in NovaEQ (or open the [latest release](https://github.com/alessandroros/NovaEQ/releases/latest)) and download `NovaEQ-x.y.z.zip`.
3. Unzip it and drag `NovaEQ.app` onto the old one, choosing **Replace**. There is no need to delete the old one first.
4. Open NovaEQ. macOS blocks the new version once: click **Done** (not *Move to Bin*), then
   **System Settings → Privacy & Security → Open Anyway**.

You don't need to grant ChatMix's audio permission again: every release is signed with the same certificate,
so macOS recognizes the update as the same app.

## Usage

Click the headphones icon in the menu bar.

- **Overview** tab: battery, noise control, the equalizer and your profiles. Drag the points of the curve (double-click one to reset it), then **+** to save a profile. Click a profile to apply it; the dial button picks one of the presets stored in the base.
- **Settings** tab: microphone, audio, ChatMix, wireless, base station display, language and *Open at login*.

### ChatMix

Turn on **Settings → ChatMix** and choose your chat apps (everything else counts as game audio).
Press the volume dial on the base or the headset to switch it between volume and ChatMix, then turn it.
The first time, macOS asks for permission to capture other apps' audio: NovaEQ uses it only to set their
volume on the way to the headset, nothing is recorded. ChatMix works while NovaEQ is running; the equalizer
works even when it is not, because it lives in the base station.

Sliders are sent to the headset live; settings are written to the base station's memory only once you stop changing them, so they survive a power cycle without wearing out its flash.

Profiles are stored in `~/Library/Application Support/NovaEQ/profiles.json`.

### Command line

A small CLI is included for scripting and debugging:

```bash
novaeq-cli status                    # read every setting from the base
novaeq-cli eq 4 3 1.5 0 -1.5 -1.5 0 1.5 3 3.5 [--save]
novaeq-cli set BD 2 --nosave         # raw command: noise mode = ANC
```

## Help test other headsets

**Wanted: owners of other Arctis Nova headsets.** NovaEQ only supports the Nova Pro Wireless because
that is the only one I have. The other models (Nova Pro wired, Nova Pro Omni, Nova Elite, Nova 7 / 7X / 7P,
Nova 5 / 5X, Nova 4, Nova 3) each use a different USB protocol, and sending them the wrong commands could
change the wrong setting, so a model is added only after someone has tested it on the real headset.

If you have one and a Mac:

1. Plug it in and open NovaEQ: it recognizes the headset and shows **Ask for support on GitHub**.
   Click it, or [open an issue](https://github.com/alessandroros/NovaEQ/issues/new) with the model name and its USB id
   (System Information → USB, e.g. `1038:2202`).
2. I prepare a development build for your model and send it to you in the issue.
3. You try it and say what works. Nothing is published until you confirm it.

It takes about 15 minutes of your time, and no technical knowledge is needed.

## Build from source

Requires Xcode 16+ (Swift 6).

```bash
git clone https://github.com/alessandroros/NovaEQ.git
cd NovaEQ
./build-app.sh --install    # builds a universal NovaEQ.app and copies it to ~/Applications
```

Project layout:

| Path | What |
|---|---|
| `Sources/NovaCore` | HID protocol (`NovaDevice`), settings parser, profile storage |
| `Sources/NovaEQ` | SwiftUI menu bar app |
| `Sources/novaeq-cli` | command line tool |
| `Resources/*.lproj` | translations — PRs for new languages are welcome! |
| `scripts/release.sh` | builds the release zip and updates the Homebrew cask |
| `Casks/novaeq.rb` | Homebrew cask (this repo is also the tap) |

## How it works

The base station exposes a vendor HID interface (usage page `0xFFC0`). Every command is a 31-byte output report `06 <cmd> <args…>`:

| Command | Meaning |
|---|---|
| `2E n` | EQ preset (4 = custom) |
| `33 b0…b9` | custom EQ, each band = `0x14 + 2 × dB` |
| `39 n` / `37 n` / `27 n` | sidetone 0-3 / mic volume 1-10 / gain (1 low, 2 high) |
| `BD n` / `B9 n` | noise mode (0 off, 1 transparency, 2 ANC) / transparency level |
| `85 n` / `83 n` / `89 n` | display brightness / dim timer / home screen |
| `BF n` / `C1 n` / `C3 n` | mic LED / auto power off / wireless mode |
| `49 n` / `8D n` | let the dial switch to ChatMix / Sonar icon on the display |
| `20`, `80`, `B0` | read audio / display / wireless+battery status |
| `09` | save settings to flash |

Unsolicited reports (knob changes, battery, ChatMix dial) arrive with report ID `07`, e.g. `07 45 <game> <chat>`.

This protocol was documented by the great work of [HeadsetControl](https://github.com/Sapd/HeadsetControl) and [Linux-Arctis-Manager](https://github.com/elegos/Linux-Arctis-Manager) — thank you!

## Disclaimer

NovaEQ is an independent project, **not affiliated with or endorsed by SteelSeries**. "SteelSeries" and "Arctis" are trademarks of their respective owner. It talks to the device using reverse-engineered commands: it works for me, but use it at your own risk.

## License

[GPL-3.0](LICENSE)

---

## Italiano

NovaEQ è una piccola app per la barra dei menu di macOS che porta sul Mac l'**equalizzatore personalizzato** e le impostazioni delle **Arctis Nova Pro Wireless**, che SteelSeries offre solo su Windows: profili EQ (anche per la musica, non solo per i giochi), ChatMix come Sonar su Windows (macOS 14.2+), ANC/trasparenza, sidetone, microfono, modalità wireless, display della base e batteria.

**Installazione:** `brew tap alessandroros/novaeq https://github.com/alessandroros/NovaEQ`, `brew trust alessandroros/novaeq` e poi `brew install --cask novaeq`, oppure scarica lo zip dalle [release](https://github.com/alessandroros/NovaEQ/releases/latest).
Al primo avvio macOS la blocca perché non è notarizzata: vai in **Impostazioni di Sistema → Privacy e sicurezza → Apri comunque**.

**Aggiornamento:** quando esce una nuova versione, accanto a *NovaEQ* compare una freccina blu e in **Impostazioni → App** trovi il pulsante.
- Con Homebrew: `brew upgrade --cask novaeq` (il pulsante copia il comando).
- A mano: esci da NovaEQ (**Impostazioni → Esci da NovaEQ**), scarica lo zip, trascina la nuova `NovaEQ.app` sopra la vecchia scegliendo **Sostituisci**, poi riaprila. macOS la blocca una volta per ogni nuova versione: premi **Fine** (non *Sposta nel Cestino*) e poi **Impostazioni di Sistema → Privacy e sicurezza → Apri comunque**.

Profili, app di chat e impostazioni restano; il permesso audio del ChatMix non viene richiesto di nuovo.

L'app è in italiano se il Mac è in italiano; altrimenti scegli la lingua in **Impostazioni → App → Lingua**.

**Cerchiamo tester con altre cuffie Arctis Nova** (Nova Pro cablata, Nova 7, Nova 5, Nova 3, Elite…): ogni modello usa comandi diversi e lo aggiungiamo solo dopo averlo provato sulla cuffia vera. Se ne hai una, collegala e apri NovaEQ: comparirà il pulsante **Chiedi il supporto su GitHub**, che apre una richiesta già compilata. Ti preparo una versione di prova da provare; bastano circa 15 minuti, senza conoscenze tecniche.
