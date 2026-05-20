# Size Capsule

![MIT License](https://img.shields.io/badge/license-MIT-green)
![macOS 13+](https://img.shields.io/badge/macOS-13%2B-blue)
![Swift](https://img.shields.io/badge/Swift-AppKit-orange)

A tiny native macOS menu bar tool that shows the total size of the files or folders currently selected in Finder.

Size Capsule sits in the menu bar as a compact capsule such as `0.7MB` or `24MB`. Select one or more Finder items, and it calculates the total allocated size. Folders are scanned only when the selection changes, so it avoids constantly walking the disk.

## Features

- Native Swift/AppKit app.
- No Electron, Node runtime, or persistent helper script.
- Reads the current Finder selection.
- Shows selected file or folder size in a compact menu bar capsule.
- Supports multiple selected items and folder totals.
- English by default.
- Built-in Simplified Chinese UI: choose `Language -> 简体中文` from the menu.
- Per-user LaunchAgent install for automatic startup after login.

## Install

Requires macOS 13 or later.

1. Download the latest `Size-Capsule-*.dmg` from [Releases](https://github.com/hboyboy3277/size-capsule/releases).
2. Open the DMG.
3. Drag `Size Capsule.app` into `Applications`, then open it.

No Xcode or command line tools are needed to install the app.

> Size Capsule needs macOS Automation permission to read Finder's current selection. If macOS asks for Finder access, allow it. The first releases are not notarized yet; if macOS blocks the app, right-click `Size Capsule.app`, choose `Open`, then confirm once.

## Development

Most people can ignore this section. It is only for building the app from source.

<details>
<summary>Build from source</summary>

Developer requirements:

- macOS 13 or later
- Xcode command line tools

Build from source:

```sh
make build
```

Package a release build:

```sh
make package
```

Install a local development build:

```sh
make install
```

Run temporarily:

```sh
make run
```

Uninstall:

```sh
make uninstall
```

Clean build output:

```sh
make clean
```

</details>

## Roadmap

- Signed and notarized release builds.
- Optional GB display for very large selections.
- Configurable units.
- Faster progress feedback for very large folders.

## Contributing

Bug reports, feature ideas, and pull requests are welcome. If you notice confusing behavior, please open an issue with your macOS version, Mac model, and what Finder items were selected.

For code changes, please keep the app native and lightweight. The project intentionally avoids heavy runtimes and background services.

## License

MIT
