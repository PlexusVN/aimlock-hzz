# Changelog

All notable user-facing changes are documented in this file.

## [2.5.0] - 2026-12-21

**hotd0g-only build.** The engine route matrix now admits exactly one provider.

### Changed

- `ExploitSupportPolicy.accessProvider` / `effectiveAccessProvider` return only
  `.hotdog` (inside hotd0g's verified range) or `.unsupported`. The legacy
  `3105` kernel route and the `worse_query` route can no longer be selected on
  any OS or build, and the App Group fallback chain is gone.
- `supports3105`, `supportsWorseQuery` and `supportsKernelExploit` are
  hard-wired to `false`. The symbols stay declared so callers and self-checks
  still enumerate the matrix, but no code path can pick a retired engine.
- Startup no longer probes App Group availability or waits for a second engine
  (`App.detectSupport`). A missing hotd0g support now reports the OS version
  directly instead of waiting for a probe that can never arrive.
- Onboarding shows `hotd0g` for every supported iOS range (16.x / 17.x / 18.x /
  26.0–26.7.3 / 27.x); the per-build list no longer advertises `3105` or
  `worse_query`.

### Behaviour

- On a signed build without App Group (for example an iOS 27.2.1 enterprise
  profile) the app selects hotd0g immediately. It never falls back to
  worse_query, MHA, LaunchServices or the kernel exploit.
- Outside hotd0g's verified range the app reports "Không hỗ trợ" and never
  invents a sandbox handle.

### Verification

- `Tests/EnginePolicySelfCheck.swift` — rewritten as a hotd0g-only matrix
  (428 assertions): every OS/build is checked to never return `.legacy3105` or
  `.worseQuery`, and an App Group never resurrects a retired route.
- `Tests/EngineDispatchSelfCheck.swift` — rewritten: single preparation gate,
  hotd0g grant wins on every supported release, no MHA / LaunchServices /
  bad_query traffic, unsupported releases stay inert.
- `Tests/IOSCompatibilitySelfCheck.swift` — rewritten and executed locally with
  Swift 6.0.3: 20 OS/build checks, retired routes hard-wired off.
- `Tests/test_worse_query_wiring.py` and `Tests/test_strict_engine_routing.py`
  updated to the new routing contract.
- Full suite on Linux + Swift 6.0.3: **96 tests OK** (9 skipped — macOS-only
  CryptoKit / ObjC ARC / SecTrust). `ReleaseTools/check_production.py` OK, the
  six explicit CI scripts OK, certificate-pin and protected-lease self-checks OK.

### UNTESTED

- No Xcode / iOS SDK on this machine: no IPA build, no archive, no on-device
  run. Compilation confirmation remains macOS CI.
- The real hotd0g route (FileProvider carrier + siriactionsd) is still
  UNTESTED on a physical device.
- 24 warnings from `mcm_bridge.m` are pre-existing and do not fail the build.

## [2.4] - 2026-11-12

### Changed

- Bumped app version to 2.4 (build 37).

### Fixed

- Included administrator-authorized device recovery after reinstall/reset, durable enrollment retries and recovery during catalog refresh. See [verification and deployment limits](docs/IDENTITY_RECOVERY_FIX_20261112.md).

## [2.3] - 2026-11-12

### Changed

- Bumped app version to 2.3 (build 36).
- Unified engine routing across iOS 16–27 (legacy 3105, worse_query on-device direct container access, AirLift fallback).
- Hardened HWID persistence, Keychain recovery and authentication resilience.

## [2.0] - 2026-11-07

### Changed

- Modernized Profile tab UI with Dark Gaming theme (Xanh `#147DFF` — Tím `#5865F2` — Hồng `#EC4899`).
- Streamlined Settings view.
- Bumped app version to 2.0.

## [1.2.10] - 2026-11-06

### Fixed

- Completed on-device AirLift pairing from the validated staging record instead of rejecting the transient `waitingSettings` state as an empty credential file.
- Preserved atomic file protection and Keychain ordering when promoting a new AirLift pairing record.
- Added device-identity recovery and protected-download diagnostics needed by installations whose previous identity was revoked.

### Verification

- Added pairing-completion and device-recovery regression checks to the unsigned IPA workflow.

## [1.0.1] - 2026-08-15

### Added

- Bundle-tree Patch workspace v2 under `On My iPhone/3105/Patches`, synchronized automatically when applying or exporting.
- Multiple independent Files tabs with preserved navigation state.
- ZIP extraction with path, symbolic-link, CRC, and available-space validation.
- Responsive iPad split-view and landscape navigation.
- Home toggles for showing or hiding Cleaner and Wallpaper features.

### Changed

- Patch creation from an app-container file or folder now captures the stable bundle identifier and editable destination tree automatically.
- Patch package imports no longer use the previous fixed payload-size or file-count ceiling; practical device storage and memory still apply.
- Files and Patch screens now use consistent grouped cards, compact icons, balanced nested rows, and stable search presentation.
- Legacy v1 `.3105` packages remain importable and usable.

### Fixed

- Patch Restore now restores files that existed before Apply, removes files introduced by the patch, and removes patch-created folders after they become empty.
- File navigation remains at the current folder when switching app sections and restores the correct folder independently for each Files tab.
- Empty Patch and Cleaner actions now share the same visual treatment.
- Corrected PosterBoard wallpaper activation guidance and the iOS 27 Collections prerequisite.
- Refined navigation icon rendering and nested file-row spacing.

### Compatibility

- Verified iOS 26.0–26.6.1.
- Verified iOS 27 Developer Beta 1–4, including Public Beta 1–2 mappings listed in the app.
- Added iPhone and iPad interface support; device-level features still require enterprise signing.

## [1.0 beta 3] - 2026-08-14

### Added

- Bundle-based App Data Browser with MHA-C2 container discovery.
- Native file operations: search, multi-file import, rename, delete, create file/folder, and conflict handling.
- Portable `.3105` patch projects with optional password protection and file/folder rules.
- Limited per-app cleaner for `Library/Caches` and `tmp`.
- Wallpaper Lab for validated `.tendies` packages with installation receipts and targeted reset.
- English, Vietnamese, and Simplified Chinese localization.

### Changed

- Simplified the app into a five-tab, native SwiftUI layout inspired by focused iOS container tools.
- Moved the enterprise-signing notice below device information on Home.
- Refined the orange accent, empty states, actions, and navigation presentation.

### Fixed

- Stabilized persistent search presentation in app and file browsers.
- Fixed native document selection for replacement files and `.3105` package imports.
- Resolved bundle-name mapping for enumerated app containers where metadata is available.
- Limited wallpaper reset to active content installed by 3105.
- Corrected Cleaner layout when no removable app data is found.

### Compatibility

- Verified iOS 26.0–26.6.1.
- Verified iOS 27 beta 1–4 builds listed in the app.
- Unlisted iOS 27 builds remain disabled until explicitly verified.
