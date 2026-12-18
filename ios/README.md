# Save Garage — Leonida Edition (iOS)

Native SwiftUI iPhone shell for GTA VI Save Garage, styled with a Leonida pink / coral / violet palette and iOS Liquid Glass.

## iOS scope
- Native SwiftUI navigation and Liquid Glass surfaces.
- Xbox-only product scope: no PS5 transfer screens or PS5 setup.
- Local file library with multi-file import, sharing/export and deletion.
- Xbox Cloud screen that explains the current platform blocker rather than showing a fake connected state.

## Xbox Cloud support blocker
The existing Xbox connector is experimental and Windows-only. Its `engine/xbox_cloud/native_bridge.py` starts a PowerShell process and uses the signed-in Windows Xbox app package's `Microsoft.GamePlatform.Services` library to authenticate and sign each Connected Storage request. The broker documentation explicitly says Windows only.

Microsoft's documented Xbox services client flow requires an XSTS token **and** a request signature returned by `XUserGetTokenAndSignatureUtf16Async`. That client API is part of the Xbox GDK / Xbox client stack, not a public iOS API. The Swift target therefore does not attempt to collect Microsoft passwords, scrape Xbox app tokens, or present a broken "Connect Xbox" button.

Until Microsoft exposes a supported iOS client-signing path (or a Windows Xbox-app broker is available as a trusted companion), this app cannot directly read or write Xbox cloud saves from an iPhone. This is a platform/authentication limitation, not a UI issue.

## Build
Install XcodeGen, then run:

```sh
xcodegen generate --spec ios/project.yml
xcodebuild -project ios/SaveGarageLeonida.xcodeproj -scheme SaveGarageLeonida -sdk iphoneos -configuration Release
```

The GitHub Actions workflow produces an unsigned IPA artifact. It must be signed before installation (for example, with a personal Apple development certificate or a trusted sideloading workflow).
