# Release checklist (v0.2.0)

## Before anyone else gets a copy
- [ ] **Mixamo animations** (`assets/animations/mixamo/`): Mixamo allows using them in a game but not redistributing
      the raw files. The GitHub repository is public: make it private, or remove that folder from the repo and keep
      it only in the exported game.
- [ ] No keystores, Apple Team ID or `.env` in the repo (the iOS preset keeps `0000000000`; pass the real team only to
      `xcodebuild`). `export_presets.cfg` must not hold passwords.
- [ ] All tests pass (see README), `tests/sim_balance.tscn` runs without errors.
- [ ] Version: `project.godot` `config/version` and the four presets in `export_presets.cfg`.

## Windows (one .exe, the data is inside)
```
godot --headless --path . --export-release "Windows Desktop" build/pc/windows/DiaDao.exe
```
Tested only by exporting on a Mac; run it once on a Windows PC. Windows SmartScreen may warn (unsigned).

## macOS (unsigned, universal)
```
godot --headless --path . --export-release "macOS" build/pc/macos/DiaDao.zip
```
Unzip. On another Mac: right-click the app → Open the first time (Gatekeeper). A signed, notarised build needs an
Apple Developer account (set `codesign/*` and `notarization/*` in the preset).

The export templates for the desktop presets are in the Godot templates folder
(`~/Library/Application Support/Godot/export_templates/4.7.2.stable/`: `macos.zip`, `windows_*_x86_64*.exe`); the
official `Godot_v4.7.2-stable_export_templates.tpz` has them all.

## iOS (device / TestFlight)
1. `godot --headless --path . --export-debug "iOS" build/ios_device/DiaDao.ipa` (an Xcode project: the preset has
   `export_project_only`).
2. Open `build/ios_device/DiaDao.xcodeproj` in Xcode, set your Team and signing, then Product → Archive →
   Distribute App → TestFlight (needs a paid Apple Developer account and an app record in App Store Connect with the
   bundle id `com.diadao.ironearth`).
3. Command line to a connected phone: see section 6 of `doc/dia-dao-3d-plan.md` (`xcodebuild … DEVELOPMENT_TEAM=…`,
   `xcrun devicectl device install app …`).

## Android
`godot --headless --path . --export-release "Android" build/dia-dao.apk` with your own release keystore set in the
preset (never commit it); `--export-debug` for a test APK. Details in section 6 of the plan.

## Known limits
- The first target was the phone; desktop play (mouse capture, keys) is newer and tested with scripted input only.
- Sounds and music are synthesised placeholders; the soldier models are a few MakeHuman variants.
- The loot-and-shoot bot in `tests/sim_balance.gd` dies on day 2: see the plan's "Release-prep round".
