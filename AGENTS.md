# Project update and release checklist

Read this file before starting every application update or release. Check each item against the current repository state.

## Published game-data hot updates

- Before changing release code, inspect the `release-info` branch history since the previous application release and read its current `game-data.json`. Check every referenced icon under `icons/`.
- Compare the newest published patch version, summary, names, durations, and icon files with `VillageTracker/Core/GameData/`. Carry the newest published patch into the bundled data so a clean install receives it immediately.
- Keep the bundled JSON and icons available to both the main app and WidgetKit extension. Update both `VillageTracker/Package.swift` resources and `VillageTracker/Scripts/generate_project.py` when adding resource files.
- Preserve later online updates. A stored patch newer than the bundled patch must win, while a remote patch newer than both must still be offered. Verify a clean install with no stored patch uses the bundled version.

## Version and project details

- Keep `MARKETING_VERSION` and `CURRENT_PROJECT_VERSION` in `VillageTracker/Config/Shared.xcconfig` aligned with the main app and widget Info plists. Increment the build number for a new binary.
- Keep the installed main app and widget display names as `COC小助手` with no space. The IPA filename is `VillageTracker-<version>.ipa`. Never rewrite `CFBundleDisplayName` to `VillageTracker` while packaging. Keep the current-account and self-selected-account widget configurations distinguishable in their configuration names.
- Preserve the shared-container compatibility logic in `VillageTracker/Core/SharedGroupPlan.swift` and `VillageTracker/Shared/SharedStore.swift`. The app and widget must use an App Group authorized for both signed bundles.
- Keep README version links, `docs/RELEASE_NOTES_<version>.md`, and `docs/DEVELOPMENT.md` aligned with the release being prepared. Do not publish a release before its notes and IPA are ready.
- For SideStore packages, use `VillageTracker` only in the app bundle filename and IPA filename. Keep `CFBundleDisplayName` as `COC小助手` for both the main app and widget. Name the local IPA and GitHub Release asset `VillageTracker-<version>.ipa`.

## Validation and publication

- After running `VillageTracker/Scripts/generate_project.py`, review the project-file changes and confirm the bundled data folder is copied into both app bundles.
- Run the Swift package tests and a device Release build. Inspect the built app and widget for matching version/build values, their expected bundle IDs, the current embedded hot-update data, the icon, and the shared-container configuration.
- Build the SideStore IPA and validate its signature structure, extension, permissions, metadata, and checksum. Do not include certificates, provisioning profiles, private keys, real village data, or local diagnostic output in a release.
- Publish the source changes to the repository's `main` branch. Create tag `v<version>` and Release `COC小助手 <version>`. Name the GitHub IPA asset `VillageTracker-<version>.ipa`. Attach the versioned SHA-256 file, then verify the published assets and README URLs.
