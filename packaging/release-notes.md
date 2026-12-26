**Early beta 0.7.0: pen types, turning things, all your pages in one place, smoother PDFs and tidier menus.**

### New

- **Pen types:** tap the pen again to choose *Pen*, *Fountain pen* (thick one way, thin the other) or *Brush* (press harder, or go slower with a finger, for a thicker line).
- **Marker with a flat tip**, like a real one: wide across, thin down. The round tip is still there: tap the marker again.
- **Turn anything you select** with the round handle above it: writing, shapes, text, notes and pictures. It clicks into place every 45°.
- **All pages at a glance:** tap the page number. On the board you can open, add and delete pages (with undo); on a PDF one tap goes to the page.
- **Double tap for the hand:** two taps on one spot switch to the hand, two more bring your tool back.
- **Time, date and day** on the page as text that keeps itself up to date. Move it, resize it, change its colour.
- **Files on USB sticks and SD cards** are found too (not on iPhone and iPad, which do not allow it).
- **Settings**, in the side panel: the main bar on the left, on the right or at the bottom, and PDFs that zoom freely like the board.

### Better

- **PDFs glide** on when you let go, and stop at a touch.
- **PowerPoint text** is drawn with the right fonts, or free ones of the same width, so lines no longer run into each other. Bullets such as ✓ and ➢ show as they should, not as letters.
- **Menus:** the 3-dot menu has short lists (tools, date and time, geometry tools), and the side panel has tabs.
- **27 shapes** instead of 73, so the useful ones are easy to find. Boards with the others still open and show them.
- **The file chooser** searches the whole device, shows files as it finds them, and can list names instead of pictures.
- **Geometry tools with a mouse:** the wheel or the right button turns the tool under it.
- Blue and white buttons (red only confirms deleting), circles that are always round, a silent timer, and the original app icon.

### Fixed

- A tap that closes a panel no longer leaves a dot on the board.
- Split screen: each side has its own zoom button, and the tools no longer lie over the file chooser.
- On low screens the whole tool panel can be reached.

### Good to know

- **Boards saved by 0.7.0 do not open in older versions.** Boards from older versions open in 0.7.0.
- PowerPoint is still experimental: animations, video and sound are not shown.

### Since 0.6.0, but never in these notes

- **PowerPoint inside Boarded** (0.6.0): open `.pptx` lessons without another app or the internet, and write on every slide.
- **Slides fill the screen** (0.6.1).
- **Crash report** (0.6.2): if Boarded froze or closed, it offers a report to copy. Your drawings and files are never in it.
- **Clean slide show** (0.6.3): one button hides all the others, a tap goes to the next slide, and the slide's own buttons and links work.

### Which file do I download?

| Your device | Download | How to install |
|---|---|---|
| **Windows** (most PCs) | `Boarded-windows-x64-setup.exe` | Run it. If SmartScreen warns, click **More info → Run anyway** (the app is not code-signed yet). Uninstall from Settings → Apps. |
| **Windows on ARM** (Snapdragon laptops) | `Boarded-windows-arm64-setup.exe` | Same as above. |
| Windows, no install | `Boarded-windows-x64.zip` / `Boarded-windows-arm64.zip` | Unzip anywhere and run `boarded.exe`. |
| **macOS** (Intel and Apple silicon) | `Boarded-macos.dmg` | Open it, drag **Boarded** to **Applications**. First launch: open it once, then go to **System Settings → Privacy & Security** and click **Open Anyway** (the app is not notarized yet). |
| **Ubuntu, Debian, Mint, Raspberry Pi OS** (64-bit PC) | `boarded_amd64.deb` | Double-click it, or `sudo apt install ./boarded_amd64.deb`. Start it from the app menu or with `boarded`. Remove with `sudo apt remove boarded`. |
| Same, on **ARM** (Raspberry Pi 4/5 64-bit, ARM laptops) | `boarded_arm64.deb` | Same as above. |
| Other Linux | `Boarded-linux-x64.tar.gz` / `Boarded-linux-arm64.tar.gz` | Unpack, run `Boarded/boarded` (needs GTK 3). |
| **Android** (almost every phone and tablet) | `Boarded-android-arm64-v8a.apk` | Open it and allow installing from this source. |
| Older 32-bit Android | `Boarded-android-armeabi-v7a.apk` | Same. |
| Android emulator, Chromebook | `Boarded-android-x86_64.apk` | Same. |
| **iPhone / iPad** | `Boarded-ios-unsigned.ipa` | Install with [AltStore](https://altstore.io) or [Sideloadly](https://sideloadly.io) using your Apple ID. |

**Updating on Android:** from 0.4.0 the APKs carry Boarded's own signature, so new versions install over old ones. If you have 0.3.x or older, uninstall it once first.
