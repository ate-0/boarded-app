# Boarded

An open source school whiteboard app that is designed to be easy to use pretty light on resources and has many handy features like it's own PowerPoint and pdf reader for teaching your students in every OS possible, except apple it isn't even tested and needs to be sideloaded.

**Beta (0.10.0).** Runs on Android, iOS/iPadOS, Windows, macOS and Linux, installed by sideloading (no app stores).

## Status

Currently in Beta looking for beta testers features are listed below.

## Using it

First is the pen bar it has most of the needed tools like a pen with writing types changing color opacity and thickness a marker with the same settings and eraser with three types part lasso and pixel with changeable thickness, text with changing style color and opacity shapes with fill or no changing style color and tickness and lines with changing color type tip and thickness many tools like geometric tools a calculator name picker and dice a sticky note date and time and a changeable background you can split screen with a pdf or PowerPoint or open them independently and a pages system for the board you can change the main pen bar place and turn dark mode on or off.

## Download

Pick your device; each link downloads the newest version apple versions are not recommended so use the upcoming web version.

| Device | Download | Install |
|---|---|---|
| **Windows** (most PCs) | [Installer (x64)](https://github.com/ate-0/boarded-app/releases/latest/download/Boarded-windows-x64-setup.exe) · [portable zip](https://github.com/ate-0/boarded-app/releases/latest/download/Boarded-windows-x64.zip) | Run the installer. If SmartScreen warns: **More info → Run anyway**. Remove it in Settings → Apps. |
| **Windows on ARM** (Snapdragon) | [Installer (ARM64)](https://github.com/ate-0/boarded-app/releases/latest/download/Boarded-windows-arm64-setup.exe) · [portable zip](https://github.com/ate-0/boarded-app/releases/latest/download/Boarded-windows-arm64.zip) | Same as above. |
| **macOS** (Intel and Apple silicon) | [Disk image (.dmg)](https://github.com/ate-0/boarded-app/releases/latest/download/Boarded-macos.dmg) | Open it, drag **Boarded** to **Applications**. First launch: open it once, then **System Settings → Privacy & Security → Open Anyway**. |
| **Ubuntu, Debian, Mint, Raspberry Pi OS** (64-bit PC) | [.deb (amd64)](https://github.com/ate-0/boarded-app/releases/latest/download/boarded_amd64.deb) | Double-click it, or `sudo apt install ./boarded_amd64.deb`. Start it from the app menu. |
| Same, on **ARM** (Raspberry Pi 4/5 64-bit, ARM laptops) | [.deb (arm64)](https://github.com/ate-0/boarded-app/releases/latest/download/boarded_arm64.deb) | `sudo apt install ./boarded_arm64.deb` |
| Other Linux | [x64 .tar.gz](https://github.com/ate-0/boarded-app/releases/latest/download/Boarded-linux-x64.tar.gz) · [arm64 .tar.gz](https://github.com/ate-0/boarded-app/releases/latest/download/Boarded-linux-arm64.tar.gz) | Unpack, run `Boarded/boarded` (needs GTK 3). |
| **Android** (almost every phone and tablet) | [APK (arm64)](https://github.com/ate-0/boarded-app/releases/latest/download/Boarded-android-arm64-v8a.apk) | Open it and allow installing from this source. |
| Older 32-bit Android | [APK (armv7)](https://github.com/ate-0/boarded-app/releases/latest/download/Boarded-android-armeabi-v7a.apk) | Same. |
| Android emulator, Chromebook | [APK (x86_64)](https://github.com/ate-0/boarded-app/releases/latest/download/Boarded-android-x86_64.apk) | Same. |
| **iPhone / iPad** | [IPA (unsigned)](https://github.com/ate-0/boarded-app/releases/latest/download/Boarded-ios-unsigned.ipa) | Install with [AltStore](https://altstore.io) or [Sideloadly](https://sideloadly.io), which sign it with your Apple ID. |

All versions and release notes: [Releases](https://github.com/ate-0/boarded-app/releases).


## Layout

```
lib/
  app.dart, theme.dart            app and colours
  board/                          board screen, pages, page switcher, actions menu
  tools/                          tools, toolbar, tinting, palette (generated)
  widgets/                        pills, icon buttons
assets/tools/*.svg                pen, marker, eraser, ruler (tintable, traced from the art)
assets/icons/*.svg                Material Symbols (Rounded, light) used in the UI
design/                           concept sketches, cut-out masters, palette, 48 px icons
tool/assets/                      asset pipeline and its checks (Python)
.github/workflows/                CI (every push) and Build apps (all six platforms)
```

## Assets

The tool art and icons were made from the original `Assets` folder by a reproducible pipeline:

```sh
pip install -r tool/assets/requirements.txt
python tool/assets/build_assets.py        # cut-outs, palette, concept images
python tool/assets/svg_tools.py           # tool SVGs (measured with measure.py / fit_shapes.py)
tool/assets/fetch_icons.sh                # Material Symbols
python -m unittest tool/assets/test_assets.py
```

See [design/README.md](design/README.md) for what each step does and how it was checked.

## Credits

Icons: [Material Symbols](https://fonts.google.com/icons) by Google, Apache License 2.0.
Fonts: [Fredoka](https://github.com/hafontia/Fredoka-One) (the logo), [Inter](https://github.com/rsms/inter) and
[Noto Sans Arabic](https://github.com/notofonts/arabic), SIL Open Font License.
PDF rendering: [pdfrx](https://pub.dev/packages/pdfrx) (PDFium). SVG: [flutter_svg](https://pub.dev/packages/flutter_svg).
PowerPoint: [pptxed](https://github.com/ate-0/pptxed), MIT License.
PowerPoint shapes: the ECMA-376 preset shape definitions as shipped by [Apache POI](https://poi.apache.org/)
(Apache License 2.0). Slide fonts the device does not have are drawn with free fonts made to the same widths
(SIL Open Font License): [Carlito](https://github.com/googlefonts/carlito) for Calibri,
[Liberation](https://github.com/liberationfonts/liberation-fonts) Sans, Serif and Mono for Arial, Times New Roman and
Courier New, [Caladea](https://github.com/huertatipografica/Caladea) for Cambria. Videos in slides:
[video_player](https://pub.dev/packages/video_player) and [video_player_win](https://pub.dev/packages/video_player_win), BSD License. Reading `.pptx`: [archive](https://pub.dev/packages/archive) and [xml](https://pub.dev/packages/xml).


## Trivia

Looking for beta testers and your name will be credited for bugs or a recommendation.
