# Clip

A macOS menu bar clipboard manager. The Blood code manages history, matching, and previews. Objective-C connects it to AppKit, the system pasteboard, and the global shortcut.

## Run

On macOS 15 or later with Blood and the Xcode Command Line Tools installed:

- `blood build` compiles the menu bar app to `./clip`. Run `./clip` to launch it directly.
- `make app` runs `blood build`, packages that executable with its icon and metadata, and signs `build/Clip.app`. Run this to refresh the Finder app after changes.
- `make run` builds and opens the bundle. `blood run` launches the standalone app during development.

Run one instance at a time so it can register **Option–Space**. Copy text or an image after launching Clip. If macOS asks for pasteboard access, allow it for Clip to record copies from other apps.

- **Option–Space** opens or closes the picker. You can also choose **Show Clipboard** from the menu bar.
- Type to search the full history. The picker shows the five most recent matches. Search for `image` or dimensions like `1920x1080` to find images.
- Use **↑ / ↓** and **Return**, click a row, or press **⌘1–5** to put that item back on the clipboard. Paste with **⌘V**.
- **Escape** dismisses the picker without changing the clipboard.

## History and privacy

The menu bar icon lets you pause recording, keep 5, 25 (default), or 50 items, clear history, or quit. Settings persist. History stays in memory and disappears on quit. Clearing history leaves the system clipboard intact.

Clip checks for changes every 300 ms, so rapid copies can be missed. It records plain text up to 256 KiB and image data (PNG, TIFF, JPEG, GIF, HEIC, WebP) up to 32 MiB and 40 megapixels per image. The picker shows thumbnails; selecting one restores the original image. Clip drops the oldest images when image data and thumbnails exceed 64 MiB.

Clip ignores file URLs and items marked concealed, transient, or auto-generated. Use **Copy Image** or copy a screenshot to the clipboard; copying a file in Finder only copies a file reference. Some apps copy sensitive content without marking it. Pause recording before copying anything you want to exclude.

## Project layout

- `src/` — Blood entry point, history logic, and sibling `*_tests.blood` files.
- `macos/` — AppKit bridge, picker, and app bundle metadata.
- `build/` — Generated app bundle. Run `make app` to rebuild it.

Run `blood check` and `blood test` from the project root to verify the package.
