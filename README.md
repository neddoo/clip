[![Clip — Clipboard history for macOS. The picker shows a link, two color swatches, an image thumbnail, and a command.](docs/assets/clip-banner.webp)](docs/assets/picker.png)

**Clip** keeps the text and images you copy in memory. Press <kbd>⌥</kbd> <kbd>Space</kbd> to see your five most recent clips, then type to search the full history.

> [!WARNING]
> I put Clip together as a quick experiment to try out [Blood](https://blood-lang.org/). The language is still in **pre-alpha**, so use Clip with caution, especially when copying sensitive information.

[Releases](https://github.com/neddoo/clip/releases) · [Keyboard shortcuts](#keyboard-shortcuts) · [Settings](#settings) · [Build from source](#build-from-source) · [Privacy](#history-and-privacy)

## Getting started

Clip runs on **macOS 15 or later**. [Build the app locally](#build-from-source) or check [GitHub Releases](https://github.com/neddoo/clip/releases) for the Apple Silicon download, `Clip-macos-arm64.zip`.

Open `Clip.app` and look for the paperclip in the menu bar. Copy some text or a screenshot. If macOS asks for pasteboard access, allow it so Clip can record copies from other apps.

## Keyboard shortcuts

| Shortcut | Action |
| --- | --- |
| <kbd>⌥</kbd> <kbd>Space</kbd> | Open or close the picker (customizable) |
| <kbd>↑</kbd> / <kbd>↓</kbd> | Move through the five most recent matches |
| <kbd>Return</kbd> | Copy the selected item back to the clipboard |
| <kbd>⌘</kbd> <kbd>1</kbd> through <kbd>⌘</kbd> <kbd>5</kbd> | Copy a result by position |
| <kbd>Esc</kbd> | Close the picker without changing the clipboard |

You can also click a row. Paste in your app with <kbd>⌘</kbd> <kbd>V</kbd>. To find a screenshot, search for `image` or its dimensions, such as `1920x1080`.

Copy a standalone color code like `#FF584C`, `rgb(101 214 188)`, or `hsla(280, 80%, 58%, 0.5)` to see a swatch next to it. A checkerboard shows transparency. Selecting the row copies the original code exactly as written.

## Settings

Click the paperclip in the menu bar and choose **Settings…**. Changes apply immediately and persist across launches.

- **Keyboard shortcut:** Click the current shortcut, then press a key together with Control, Option, or Command. You can include Shift. Press Escape to cancel or click the reset arrow to restore Option–Space.
- **History size:** Keep 5, 25 (default), or 50 items. Reducing the limit immediately removes older clips.
- **Version:** The installed version appears at the bottom of the window.

If a shortcut is unavailable, you can still choose **Show Clipboard** from the menu bar.

## History and privacy

Use the paperclip menu to pause recording or clear history. History disappears when you quit. Clearing history leaves the system clipboard intact.

**Pause recording before copying sensitive content.** Clip skips items marked concealed, transient, or auto-generated. Some apps leave sensitive content unmarked.

<details>
<summary>Supported formats and limits</summary>

- **Text:** Plain text up to 256 KiB. When a copy contains both text and an image, such as spreadsheet cells, Clip keeps the text unless it is only a URL.
- **Images:** PNG, TIFF, JPEG, GIF, HEIC, and WebP up to 32 MiB and 40 megapixels each. Selecting a thumbnail restores the original image. Clip drops the oldest images when image data and thumbnails exceed 64 MiB.
- **Files:** Clip ignores file URLs. Use **Copy Image** or copy a screenshot to the clipboard. Copying a file in Finder copies a file reference.
- **Timing:** Clip checks for changes every 300 ms, so it can miss rapid copies.

</details>

## Build from source

Install [Blood](https://blood-lang.org/) and the Xcode Command Line Tools, then run:

```sh
make run
```

`make run` builds and opens `build/Clip.app`. Use `make app` to build the signed bundle without launching it. For development, `blood build` produces the standalone `./clip` executable and `blood run` launches it.

### Project layout

- `src/` — Blood entry point, history logic, and sibling `*_tests.blood` files.
- `macos/` — Objective-C bridge to AppKit, the picker, and app bundle metadata.
- `docs/assets/` — README banner and full-size picker screenshot.
- `build/` — Generated app bundle.

Run `blood check` and `blood test` from the project root to verify the package.
