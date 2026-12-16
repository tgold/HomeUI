# HomeUI for iPhone

The portrait app uses the first two pages of `config/phone.json` for the
ground and upper floors and the third for energy item names. This is a
separate snapshot of selected wall controls. Rebuild after editing it.
The phone excludes MQTT and Raspberry Pi power management.

- **Home** shows solar power and consumption. Tap a favorite to open its room
  or use its switch to toggle the main light. The four favorites are selected
  by room order in `qml/Phone.qml`.
- **Räume** lists 13 rooms across two floors. Scroll for additional controls.
- **Energie** adds grid power and battery charge. All values come from openHAB.
- **Kamera** opens one MJPEG stream while the tab is active in the foreground.
- **Setup** saves the openHAB base URL and optional MJPEG URL on this device.
  Use trusted HTTPS endpoints. URLs with credentials, queries or fragments
  are rejected. The camera must work without separate authentication.
  A manually entered API token stays in memory until the app exits or the
  server changes. Clear both URLs and save to return to offline mode.

The first launch is offline unless an environment override is set. Saved
addresses are reused on subsequent launches. Verify item mappings before
using switches or room controls, which send real commands.

## Build on macOS

Install Xcode and matching Qt kits for macOS and iOS. The example uses Qt
6.12 and iOS 18. Adjust the Qt path and choose a unique bundle identifier.

```sh
"$HOME/Qt/6.12.0/ios/bin/qt-cmake" -S . -B build-ios -G Xcode \
  -DHOMEUI_BUNDLE_ID=com.example.homeui -DCMAKE_OSX_DEPLOYMENT_TARGET=18.0
cmake --build build-ios --config Debug --target homeui -- -sdk iphonesimulator CODE_SIGNING_ALLOWED=NO
open build-ios/HomeUI.xcodeproj
```

Select the homeui scheme and an iPhone simulator. Run offline first.
Check the five tabs and confirm room controls are disabled offline.
For a physical iPhone select your team under Signing & Capabilities and
enable automatic signing. The [Qt iOS platform notes](https://doc.qt.io/qt-6/ios-platform-notes.html)
cover bundle settings.

To override the saved URL at launch, set HOMEUI_OPENHAB_URL in Edit Scheme →
Run → Arguments → Environment Variables. Use a trusted HTTPS endpoint
and set HOMEUI_OPENHAB_TOKEN only if needed. Keep secrets out of shared
schemes and JSON. Allow local network access when prompted. Check state
updates after returning from the background. The environment token is only
used for the explicitly configured environment URL.

## Desktop preview

Configure a separate build with the desktop Qt kit available to CMake.

```sh
cmake -S . -B build-phone -DHOMEUI_PHONE=ON
cmake --build build-phone --config Release --target homeui
```

Run homeui from the build directory (Release on Visual Studio).
With the Qt offscreen plugin installed, set QT_QPA_PLATFORM=offscreen
and QT_QUICK_BACKEND=software and pass --smoke-test to produce
phone-preview.png and numbered screenshots of all tabs and room details
in the working directory. This uses 390 × 844 and 320 × 568 windows and
ignores saved endpoints and environment overrides. Run in a build folder
because the test replaces previous captures with the same names.
