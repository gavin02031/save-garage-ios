# Save Garage — Leonida Edition (iOS)

This folder introduces a native SwiftUI iPhone shell for Save Garage.

## Current scope
- SwiftUI navigation and a Leonida pink / coral / violet visual system.
- iOS 26 Liquid Glass surfaces.
- Native local save-file library with multi-file import, share/export and deletion.
- Embedded Save Garage web editor entry point.

## Important engine limitation
The upstream editor is a large Python application with a JavaScript UI. This first iOS target does **not** claim that the Python engine has been ported to Swift. The editor tab currently opens the hosted Save Garage web app. Native, offline save parsing/editing requires a staged port of the engine's format handlers and platform workflows, with parity tests against the existing Python implementation.

The hosted editor and the native file library are separate in this first shell; selecting a file in the library does not silently upload it. The user chooses files inside the editor's own import flow.

## Build
Install XcodeGen, then run:

```sh
xcodegen generate --spec ios/project.yml
xcodebuild -project SaveGarageLeonida.xcodeproj -scheme SaveGarageLeonida -sdk iphoneos -configuration Release
```

The GitHub Actions workflow produces an unsigned IPA artifact. It must be signed before installation (for example, with a personal Apple development certificate or a trusted sideloading workflow).
