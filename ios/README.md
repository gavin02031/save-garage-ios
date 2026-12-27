# Save Garage for iPhone and iPad

Native SwiftUI shell around the real Save Garage 1.69.1 engine. The app starts CPython on the device, serves the desktop web editor on `127.0.0.1`, and wraps it in a Liquid Glass interface that uses the same Vice City / Leonida night palette as [savegarage.dev](https://savegarage.dev).

## What already worked on `ios/leonida-swiftui-shell`

- SwiftUI tabs, Leonida colours, local file library, ASAV header inspection.
- Xbox Cloud was documented as Windows-only. The editor could not change money, cars, outfits or stats.

## What this build adds

- Upstream engine and UI from Save Garage **1.69.1**.
- On-device engine (`SAVEGARAGE_INPROC=1`, `SAVEGARAGE_HTTP=python`, `SAVEGARAGE_DATA` in Application Support).
- Full editor tabs from the desktop/web app, hosted in the native shell.
- Files import/export, share sheet, `UIFileSharingEnabled`, open-in-place.
- Pure-Python AES-256-CTR when `cryptography` cannot load. `psutil` stays optional.
- Unsigned IPA workflow: `.github/workflows/build-ios.yml`.

## Xbox Cloud boundary

On iPhone and iPad, Save Garage signs in with Microsoft in an in-app `WKWebView` sheet, completes the Xbox Live user/device/XSTS chain, and signs Title Hub and Connected Storage requests with an ECDSA P-256 key. The sheet captures `https://login.live.com/oauth20_desktop.srf`, so sideloaded builds do not need Associated Domains. That is the same HTTPS API the Windows app uses after the Xbox app signs a request. Refresh tokens stay in the iOS Keychain. Files export remains available if a send fails.

GarlicSaves sign-in, key-file load, backups and workspaces that are HTTP/file based run on device.

## UI

The native shell, tabs, sheets, file pickers and Xbox Cloud status use SwiftUI Liquid Glass (`.glassEffect` when built with the iOS 26 SDK, blurred material + specular rim on Xcode 16 / iOS 17–25) and the savegarage.dev tokens: night `#0a0a0e`, magenta `#fa2889`, coral `#fd5d62`, tangerine `#ff943c`. CI builds on `macos-15-intel` by default (override with the workflow `runner` input) and selects Xcode 26 when that image has it, otherwise the newest Xcode 16.x. The BeeWare Python 3.13 iOS xcframework and `xcodebuild -sdk iphoneos` work on both Intel and Apple Silicon Macs.

## Build

```sh
bash ios/scripts/fetch_python.sh
bash ios/scripts/stage_payload.sh
xcodegen generate --spec ios/project.yml
xcodebuild -project ios/SaveGarageLeonida.xcodeproj -scheme SaveGarageLeonida -sdk iphoneos -configuration Release CODE_SIGNING_ALLOWED=NO
```

The IPA is unsigned. Sign it with a development certificate, AltStore, SideStore, LiveContainer, TrollStore or Xcode before installing.

## Install the IPA

1. Download `SaveGarage-iOS-unsigned.ipa` from the GitHub Actions run.
2. Sign and sideload it.
3. Open Save Garage, wait for the engine, import an Xbox save from Files, then edit.
4. Sign in with Microsoft on the Xbox Cloud tab, then download, edit, and Send to Xbox from this iPhone or iPad. Files export stays available if you want a local copy.
