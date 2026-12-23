<p align="center"><img src="docs/assets/icon-512.png" width="128" alt="Nguva icon"></p>

<h1 align="center">Nguva for Mac</h1>

<p align="center"><strong>A big, quiet wall-clock screen saver for macOS.</strong><br>
Your whole screen becomes the dial: twenty-one colours, six dials, raised markers, bevelled hands, minute numbers, a real date window, a glowing Night theme and a burn-in guard.</p>

<p align="center">
  <a href="https://github.com/VictorMasoke/nguva/releases/latest/download/Nguva.dmg"><b>Download Nguva.dmg</b></a> ·
  <a href="https://victormasoke.github.io/nguva/">Website</a> ·
  <a href="https://github.com/VictorMasoke/nguva/releases">Releases</a>
</p>

<p align="center">
  <img alt="macOS 14+" src="https://img.shields.io/badge/macOS-14%2B-1A1A1A">
  <img alt="Universal" src="https://img.shields.io/badge/Apple%20silicon%20%2B%20Intel-universal-1A1A1A">
  <img alt="Size" src="https://img.shields.io/badge/size-~4%20MB-1A1A1A">
  <img alt="Price" src="https://img.shields.io/badge/price-free-E0442A">
</p>

![Nguva in Indigo with the Roman dial: warm paper surface, indigo leaf hands, Roman numerals on a railway track and a date window at three o'clock](docs/assets/shots/indigo.jpg)

*Nguva* is the Shona word for time.

## Contents

- [Features](#features)
- [Looks](#looks)
- [Install](#install)
- [Using it](#using-it)
- [Burn-in guard](#burn-in-guard)
- [Performance](#performance)
- [Build from source](#build-from-source)
- [How it works](#how-it-works)
- [Fonts and credits](#fonts-and-credits)

## Features

| | |
|---|---|
| **One surface** | The whole screen is the dial. No disc, no border: just markers and hands on a soft, lit, matte surface. |
| **Real depth** | Raised hour markers with a lit top edge and a cast shadow. Two-tone bevelled hands at three heights, each casting its own shadow. A domed centre cap. |
| **Night** | A dark dial with steel hands and markers whose luminous inserts glow, like a real watch in the dark. |
| **Minute numbers** | 5, 10, 15 … 60 around the minute track (can be turned off). |
| **Date window** | A cut-out at three o'clock: recessed frame, date wheel, and the shadow of the dial's edge. Changes at midnight. |
| **Twenty-one colourways** | *Soft:* Linen, Sage, Mist, Clay, Eucalyptus, Indigo, Olive, Ember. *Deep:* Night, Harbour, Lagoon, Forest, Iris, Emerald, Admiral. *Bold:* Chalk, Noir, Cobalt, Saffron, Vermilion, Bordeaux. Many are drawn from palettes on [Color Hunt](https://colorhunt.co). |
| **Six dials** | *Numerals* (Bauhaus-style figures), *Index* (framed batons with lume), *Quiet* (dots and four bars), *Roman* (radial numerals on a railway track, leaf hands), *Sector* (concentric rings, 1930s instrument style), *Hairline* (almost nothing on it). |
| **Three typefaces** | Jost, Instrument Serif and Big Shoulders Display, bundled under the SIL Open Font License. |
| **Seconds hand** | Smooth sweep, a ticking hand with a little spring, or none. |
| **Burn-in guard** | The clock drifts slowly across the screen. *Strong* adds wider drift and a slow size breathing. Optional dimming after an hour. |
| **Crisp, light** | Vectors at any resolution; the hands are Core Animation spins on the GPU, so CPU use is close to zero. |
| **Two ways to set it up** | The Nguva app with a live preview, or *Options…* in System Settings › Screen Saver. |

## Looks

| | |
|---|---|
| ![Lagoon, Sector dial](docs/assets/shots/lagoon.jpg) | ![Eucalyptus, Hairline dial](docs/assets/shots/eucalyptus.jpg) |
| Lagoon · Sector · Jost | Eucalyptus · Hairline · Jost |
| ![Night, Index dial with glowing lume](docs/assets/shots/night.jpg) | ![Emerald, Roman dial](docs/assets/shots/emerald.jpg) |
| Night · Index · Jost | Emerald · Roman · Instrument Serif |
| ![Linen, Numerals dial](docs/assets/shots/linen.jpg) | ![Olive, Sector dial](docs/assets/shots/olive.jpg) |
| Linen · Numerals · Jost | Olive · Sector · Instrument Serif |
| ![Iris, Hairline dial](docs/assets/shots/iris.jpg) | ![Bordeaux, Roman dial](docs/assets/shots/bordeaux.jpg) |
| Iris · Hairline · Instrument Serif | Bordeaux · Roman · Instrument Serif (bold) |

The app, with its live preview:

![The Nguva app: a live clock on the left, colour, dial, typeface and screen saver controls on the right](docs/assets/app.jpg)

## Install

1. Download **[Nguva.dmg](https://github.com/VictorMasoke/nguva/releases/latest/download/Nguva.dmg)** and drag Nguva into Applications.
2. Open Nguva. It isn't notarised yet, so the first time Control-click it and choose **Open** (or allow it in **System Settings › Privacy & Security**).
3. Pick a look and click **Install Screen Saver**.
4. In **System Settings › Screen Saver**, choose **Nguva**.

Only want the saver? Download `Nguva-Saver.zip` from the [latest release](https://github.com/VictorMasoke/nguva/releases/latest), unzip it and double-click `Nguva.saver`.

## Using it

- **Start Now** in the app runs the screen saver straight away.
- **Full-Screen Clock** (⌘↩) shows the clock on every display, as a desk clock. Any key or click ends it.
- Changes made in the app are written into the installed saver automatically.
- In System Settings, **Options…** gives the same choices. Whichever you changed last wins.
- **Remove** in the app moves the saver to the Trash.

## Burn-in guard

Static images are what burn in, so Nguva never stays still:

- **Gentle** (default): the whole clock wanders on a slow Lissajous path, about 2% of the screen, over 15 minutes.
- **Strong**: about 4% drift over 8 minutes, and the dial slowly breathes between 95% and 100% size. Best for OLED and plasma screens.
- **Dim after an hour**: after 60 minutes the picture eases down to roughly half brightness over 20 minutes.

The hands move all the time, and the drift is smooth enough that you won't notice it.

## Performance

Each hand is a Core Animation layer with one infinite rotation animation, so the window server's GPU does the turning. The code wakes once a second to check the time, keep the hands in step after sleep, and move the ticking seconds hand. The saver measures well under 1% of a CPU core. The whole app, with the saver and three fonts inside, is about 4 MB.

## Build from source

Needs macOS 14+ and Xcode or just the Command Line Tools (`xcode-select --install`).

```sh
git clone https://github.com/VictorMasoke/nguva.git
cd nguva
./build.sh            # build/Nguva.app, with Nguva.saver inside
./build.sh install    # also copy to /Applications and open it
./build.sh release    # also make the .dmg and .zip files
```

Other flags of the built binary:

```sh
build/Nguva.app/Contents/MacOS/Nguva --shots <dir>   # render the screenshots
build/Nguva.app/Contents/MacOS/Nguva --icon <dir>    # render the icon set
```

## How it works

```
Shared/      code used by both the app and the screen saver
  Theme.swift      palettes, dials, typefaces, settings (NguvaConfig)
  ClockView.swift  the clock: layer tree, hands, date window, drift, dimming
Saver/       Nguva.saver: ScreenSaverView + Options… sheet
Sources/     Nguva.app: SwiftUI window, installer, full-screen clock, stills
Fonts/       the three bundled OFL typefaces and their licences
docs/        the website (GitHub Pages)
```

- **Rendering.** The clock is a tree of small `CALayer`s: plain coloured layers for markers, tight `CAShapeLayer`s for the hand facets and lume, and tiny drawn layers for numerals and the date window. The surface is a flat colour lit by two very soft radial gradients. Nothing is one big bitmap, so memory stays low at 6K and edges stay sharp.
- **Depth.** Raised markers share one cast shadow (a single `shadowPath`) and each has a light sliver offset up-left. Night's lume glows through a coloured shadow with no offset.
- **Hands.** Each hand gets a `transform.rotation.z` animation lasting 60 s, 1 h or 12 h, repeating forever, started from the current angle. Its shadow is a blurred twin a little lower down that turns with it, so light always falls from above.
- **Settings.** The app writes `config.json` into the installed saver and re-signs it. The saver also reads `ScreenSaverDefaults` from its Options sheet, and uses whichever copy is newer.
- **Clean exit.** On macOS 14+ `legacyScreenSaver` keeps old instances alive. The saver leaves on `com.apple.screensaver.willstop`.

## Fonts and credits

- [Jost](https://github.com/indestructible-type/Jost), © 2020 The Jost Project Authors
- [Instrument Serif](https://github.com/Instrument/instrument-serif), © 2022 The Instrument Serif Project Authors
- [Big Shoulders Display](https://github.com/xotypeco/big_shoulders), © 2019 The Big Shoulders Project Authors

All three are licensed under the SIL Open Font License 1.1. The licence texts are in [`Fonts/`](Fonts) and inside the app.

---

© 2026 Victor Masoke. From the maker of [Brim](https://github.com/VictorMasoke/brim).
