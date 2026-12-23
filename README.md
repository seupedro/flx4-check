# FLX4 Check

**English** · [Português](README.pt-BR.md)

![A full test of a DDJ-FLX4: each control lights up green on screen as it responds](docs/demo-en.webp)

A free macOS app that tests every button, knob, slider and jog wheel on a DDJ-FLX4. Use it when you buy a used one, after a spill, or when a control starts acting up.

The screen shows the controller with everything in its real position. Each control turns green when it responds, and orange when something looks wrong.

## What it finds

| Problem | How the app spots it |
|---|---|
| Dead control | It never sends a signal |
| Knob or slider that stops short | It does not reach the minimum or the maximum |
| Dirty or worn knob or slider | The value jumps or spikes while you move it |
| Button that double-clicks | It fires again within 30 ms of being released |
| Stuck button | It stays on for more than 8 seconds |
| Short circuit, common after a spill | Two buttons keep firing together, or a control fires while nobody touches it |
| Jog wheel touch sensor cutting out | It drops and returns while your hand is on it |
| Bad USB cable | The app counts every time the connection drops |

An orange control is a reason to test again, not proof of a defect. Click it on the screen to redo only that control.

## Install

1. Download [FLX4-Check.dmg](https://github.com/seupedro/flx4-check/releases/latest/download/FLX4-Check.dmg) and open it.
2. Drag **FLX4 Check** to **Applications**.
3. Open the app. The first time, macOS says it could not verify it. Click **Done**, not **Move to Trash**.
4. Go to **System Settings → Privacy & Security**, scroll down and click **Open Anyway** next to FLX4 Check. You only do this once.

The warning appears because the app is not notarized by Apple, which requires a paid developer account. The full source is in this repository, and you can build it yourself instead.

You need macOS 13 or later, on Apple silicon or Intel.

### Build from source

This only needs Apple's Command Line Tools (`xcode-select --install`), and an app built on your own Mac opens without the warning.

```sh
git clone https://github.com/seupedro/flx4-check.git
cd flx4-check
./build.sh
open "build/FLX4 Check.app"
```

## Run a test

1. **Quit rekordbox.** While it is open, pressing pads can create or delete hot cues in your tracks. The app asks you to close it.
2. **Center the knobs, tempo sliders and crossfader.** A control shows "?" until you move it, because the FLX4 only reports a position when it changes.
3. **Take your hands off for 10 seconds.** This is how the app catches controls that fire by themselves.
4. **Use everything.** Press each button, move each knob and slider slowly from end to end, and turn both jog wheels from the top and from the side.
5. **Click Finish.** A report opens with the result for all 77 controls.

![Centering step: the pointers show how far each knob is from the middle](docs/center-en.webp)

## What it can't check

- **Lights:** the app lights up the buttons, but you have to look for any that stay dark.
- **Sound:** it plays a tone on each master and headphone channel, and you have to listen.
- **Microphone:** the mic input and its level knob are not tested.

## Good to know

- The app works offline and sends nothing anywhere. The last report and MIDI log stay in `~/Library/Application Support/flx4-check`.
- It opens in Portuguese or English, following your Mac. You can switch in the **Language** menu.
- It has been tested with one DDJ-FLX4 on macOS 15 with Apple silicon. The Intel version passes the self-test but has not been tried on a real Intel Mac. If yours behaves differently, please [open an issue](https://github.com/seupedro/flx4-check/issues) and attach the report.

## Contributing

It is plain Swift and AppKit with no dependencies. The code and comments are in Portuguese; issues and pull requests are welcome in either language. Run the self-test before sending a change. It does not need a controller:

```sh
"build/FLX4 Check.app/Contents/MacOS/flx4-check" --autoteste
```

## Credits

Control positions were measured from the schematic in the [Mixxx manual](https://manual.mixxx.org/2.5/en/hardware/controllers/pioneer_ddj_flx4), and the artwork was drawn from scratch. MIDI messages were checked against the mapping that ships with rekordbox and a real controller.

This is an independent project, not affiliated with or endorsed by AlphaTheta or Pioneer DJ. DDJ-FLX4 and rekordbox are trademarks of their owners.

[MIT License](LICENSE)
