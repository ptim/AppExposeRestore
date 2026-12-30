# App Exposé Restore

App Exposé Restore brings minimized windows back into **App Exposé** on macOS 27. Open App Exposé with your existing Control–Down Arrow shortcut or trackpad gesture, then click a card or use the keyboard to restore a minimized window. Cards can show a still preview of the window's contents. Finder windows are supported.

This is an independent workaround for the missing minimized-window row in macOS 27. It does not modify macOS or replace your App Exposé shortcut. Detection relies on undocumented Dock and WindowManager window layers, so a macOS update may require an app update.

> This is a fork of [moritzlg/AppExposeRestore](https://github.com/moritzlg/AppExposeRestore) that adds keyboard navigation, support for apps picked in the Command-Tab switcher, and a hardened build. The keyboard flow has been tested on macOS 27.3 with one display.

## Keyboard

1. Hold `Cmd` and press `Tab` until the app is selected.
2. Press `↓` or `↑` to open App Exposé. You can let go of `Cmd`.
3. Press `↓` to move into the row of minimized windows.
4. Pick with `←` `→`, then press `Return`.

`↑` goes back to the normal windows and `Esc` leaves App Exposé. The first plain `↓` always enters the row, even if App Exposé has several rows of normal windows. If `Tab` moves App Exposé to another app, the row follows.

## Screenshots

These macOS 27 App Exposé screenshots use neutral Script Editor windows. The same window is minimized in both comparison images; only the app's automatic display setting changes.

| Automatic display off | Automatic display on |
| --- | --- |
| ![App Exposé showing the visible demo window but no minimized-window card](docs/screenshots/before.png) | ![App Exposé with a preview card for the minimized demo window](docs/screenshots/after.png) |

With several minimized demo windows, the row expands and scrolls horizontally:

![App Exposé with nine minimized Script Editor windows in a horizontal preview row](docs/screenshots/multiple-windows.png)

## Build it yourself

Supported on macOS 27. Building requires a full installation of Xcode 26 or later. There are no external packages, services, or build accounts.

From the repository folder:

```sh
./test.sh
./build.sh
```

`build.sh` creates `build/AppExposeRestore.app`. Move it to your Applications folder, and launch it. On first use, grant the macOS permissions described below. To update the app, quit it and replace the old app bundle with the newly built one.

The build script signs the app ad hoc by default, so building it on your own Mac needs no Apple Developer account or certificate. Rebuilding with a different signature can make macOS ask for Accessibility or Screen Recording access again. For repeat local builds, you can use your own Keychain signing identity:

```sh
APP_EXPOSE_SIGNING_IDENTITY="Your local code-signing identity" ./build.sh
```

This repository distributes **source code only**. A downloadable app would need [Developer ID signing and notarization](https://developer.apple.com/developer-id/) for normal Gatekeeper handling. The Git history starts with the 0.4.0 source release after private development; it does not claim to include every earlier development step.

## Permissions

| Permission | Why it is needed |
| --- | --- |
| Accessibility | Find minimized windows, restore the selected window, and use the Dock's order and titles. On macOS 27.3 this is **System & App Protection Override**. See below. |
| Screen Recording | Show a still image of a minimized window in its card. This is optional; cards show the app icon when permission or an unambiguous image is unavailable. |

On macOS 27.3, **Choose Apps** is enough: add each app whose minimized windows you want listed. macOS never lets a chosen-apps list include the Dock, so the row then appears a moment after App Exposé opens, uses each window's own title and order, and is positioned from the Dock's size setting. If an app picked in Command-Tab has only minimized windows, the row appears unless another listed app is in the same state. **Bypass System Protections** avoids these limits but gives the app far more access than it needs.

The app links to the relevant macOS settings. Its source contains no network requests, analytics, or external dependencies. Window titles and preview images are used in memory and are not saved or transmitted by the app. Only preferences are persisted through macOS `UserDefaults`; diagnostic logs contain timing phases, counts, dimensions, and error codes, without titles or images. `build.sh` fails if the binary directly references common network or process APIs. That is a build check, not a network restriction enforced by macOS: Accessibility apps like this one cannot use the App Sandbox. Review the source before granting Accessibility and Screen Recording access.

While the row is on screen, the app claims `↓` as a temporary system shortcut, and the other arrow keys and `Return` once the row is selected. Opened from the menu, it also claims `Esc`. macOS reports only those keys, so the app never sees what you type; otherwise it sees modifier keys only. `Sources/StripNavigator.swift` holds the rules for which keys are claimed. The hardened runtime, with no entitlements, stops other programs from loading code into the app to borrow its permissions.

## Controls and languages

Everything is in the menu bar icon's menu:

- **Show Minimized Windows** opens the row for the active app without App Exposé.
- **Force Show Minimized Windows in App Exposé** is needed from macOS 27, where it starts switched on. Earlier versions already show them.
- **Show Window Previews** switches between window contents and app icons.
- Each permission has a tick once it is granted.

If the icon is hidden, open the app again to show the same menu at the pointer.

The row copies macOS 26's own look and uses the Dock's order and titles. If several windows share a title, their order may differ from the Dock's. Click anywhere else to close the row.

English and German are included. macOS chooses the language from your preferred app languages.

If you use Thaw and the menu bar icon disappears, open Thaw Settings → Menu Bar Layout. Move **App Exposé Restore** from Hidden or Always Hidden into Visible. Thaw can initially place new status items in Hidden. The app uses a stable status-item name so macOS can persist its visibility preference; Thaw manages the section separately.

## Limitations and testing

- The app is designed for macOS 27. Earlier versions show minimized windows in App Exposé themselves, so automatic display starts switched off there.
- Previews are still images, not live streams. If a preview cannot be matched safely to its window, the card keeps the app icon.
- Some apps expose minimized windows through Accessibility children instead of their ordinary window list. Both are checked, but a window hidden from both cannot be shown.

`./test.sh` checks keyboard rules, Command-Tab matching, Exposé detection, window enumeration and preview matching, preferences, rendering, and localization. For a manual check, open two windows in one app, minimize one, open App Exposé, and click the added card. Mission Control should not show the added row. To see what the app detects, without titles or keys:

```sh
log stream --predicate 'subsystem == "local.exposition.AppExposeRestore"'
```

The app icon is generated from `Tools/GenerateAppIcon.swift`. To regenerate `Resources/AppIcon.icns`, compile the generator with Xcode's Swift compiler, run it with a temporary `.iconset` directory, then convert that directory with `iconutil -c icns`.

## License

MIT — see [LICENSE](LICENSE). App Exposé Restore is not affiliated with Apple.
