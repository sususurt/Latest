# Latest Enhanced

This is an independent macOS build maintained on the [enhanced branch](https://github.com/sususurt/Latest/tree/enhanced). It starts from upstream develop at `ab574f6` and the asynchronous release notes fix in [#614](https://github.com/mangerlahn/Latest/pull/614). The original PR branch stays separate.

## Using the fork

Open the overview with the house button. Choose a release to read its notes, or use the sidebar to search, sort and filter the list. Source labels use subtle orange, indigo and teal tints for Homebrew, Web and Mac App Store. Thin separators align with app names and leave space around the selected row. Clicking an app or using the arrow keys softly slides the details in from the direction of the selection. Reduce Motion uses a short fade instead. Open uses a standard button with a small arrow in the details pane. Updates handled by Latest use the accent color. During an installation the sidebar shows progress in place of the source. The refresh icon shows progress in place. In the overview the arrows rotate during a check, then a green checkmark draws once if everything is current. Reduce Motion keeps the symbols still and uses a short fade. The overview reports failed checks separately from available updates.

Choose **Settings → Automation** or **Latest → Automation…** (Option-Command-comma). The default is a launch check plus manual refresh. Scheduled checks run hourly, daily or weekly while Latest is running. Closing the window keeps the process alive when scheduling or the menu bar is enabled. Click the Dock icon or the menu bar item to reopen. Quit stops scheduling. A missed check can run after wake.

Notifications, menu bar residency and automatic installation are opt-in. To use automatic installation, choose an interval, enable installation, then choose apps after a successful scan. The choice is tied to the app path, bundle ID and update source. Only scheduled checks start automatic installs. Running apps, ignored apps, Latest itself, App Store apps and external-only results are excluded. A manual Update All still acts on all supported non-ignored updates. Homebrew may run a cask's own upgrade scripts.

The App Store handles installations on systems where the official privileged helper would be required. The helper's Team ID requirement is unchanged. The upstream release link opens GitHub. Installing an official release replaces these enhancements. This fork shares the upstream preferences domain.

## Community work reviewed

These are selective adaptations to the develop codebase. The broad PRs targeted main and overlap with one another. No third-party builds are bundled.

| Source | Integration decision |
| --- | --- |
| [#595](https://github.com/mangerlahn/Latest/pull/595), [#596](https://github.com/mangerlahn/Latest/pull/596) | Use project-level test search paths, handle empty versions and ignore SemVer metadata. Hash bundles by the same URL used for equality. |
| [#566](https://github.com/mangerlahn/Latest/pull/566), [#586](https://github.com/mangerlahn/Latest/pull/586), [#605](https://github.com/mangerlahn/Latest/pull/605) | Cache installed metadata only. Coalesce scans and off-main snapshots. Drop stale completions and avoid sleeping in the store queue. Explicit scans rediscover nested apps. |
| [#606](https://github.com/mangerlahn/Latest/pull/606), [#607](https://github.com/mangerlahn/Latest/pull/607) | Index identifiers and names. Require an unambiguous Caskroom symlink to the installed app, recheck it and serialize upgrades. Package installers stay external. Standard Apple silicon and Intel Homebrew prefixes are supported. |
| [#611](https://github.com/mangerlahn/Latest/pull/611), [#557](https://github.com/mangerlahn/Latest/pull/557) | Add action groups, inline progress, a menu bar item, scheduling, notifications and an installation allowlist. Group General, Locations and Automation in one settings window and leave login items untouched. |
| [#602](https://github.com/mangerlahn/Latest/pull/602) | Resolve Sparkle by path and cancel deferred progress before extraction or teardown. |

## Verification

Use a full Xcode installation. The app targets macOS 13.5 or later. Tested locally on Apple silicon with Xcode 27.3. For example, from the repository root run

```sh
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
xcodebuild -project Latest.xcodeproj -scheme Latest -configuration Debug -destination 'platform=macOS,arch=arm64' CODE_SIGN_IDENTITY=- CODE_SIGNING_REQUIRED=NO test
xcodebuild -project Latest.xcodeproj -scheme Latest -configuration Release -destination 'platform=macOS,arch=arm64' CODE_SIGN_IDENTITY=- CODE_SIGNING_REQUIRED=NO build
```

Xcode generates the app's Info.plist input from the tracked template before processing and signing it. In a full checkout the build number is the commit count at HEAD. For shallow clones, source archives or a CI build number, pass a positive integer such as `CURRENT_PROJECT_VERSION=1500` to xcodebuild. To verify incremental builds, build Release with and without the override in the same directory. Compare `CFBundleVersion` in both `Latest.app/Contents/Info.plist` and `Latest.app.dSYM/Contents/Info.plist` with the override or `git rev-list --count HEAD` on each run.

A completed build is not a notarized release. For distribution use an appropriate development or distribution identity for the app and embedded code. A local ad hoc Release build may fail to load Sparkle under library validation. The local installation on the test Mac uses an app-only library validation exception and retains the other hardened runtime protections. No system security settings are changed.

Smoke-test a launch, a refresh, filtering, selection changes while notes load and reopening the automation panel. Use fixtures for installer tests. Do not run a live bulk upgrade as a smoke test.
