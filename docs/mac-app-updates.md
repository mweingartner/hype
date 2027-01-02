---
type: guide
title: Hype Mac updates
description: Install the Mac editor from a disk image and publish signed GitHub releases with Sparkle updates.
updated: 2027-01-01
---

# Hype Mac updates

## Purpose

Keep the installed Mac editor current without asking people to replace the app by hand for every release.

## Value

People can check for a fix immediately, review release notes before installing or let Hype download updates while they work. Automatic installation waits for quit.

## Scope

Sparkle runs only in the bundled Mac editor. Stacks, exported apps and command-line tools have no update client. The release build targets the architecture of the build Mac. Use Apple silicon for the current distribution. The generated feed declares the minimum macOS version and hardware requirements.

A copy built before Sparkle needs one manual installation of an updater-enabled release. The same applies if a signing key is lost and the old installation cannot verify the replacement.

## Functional details

The Hype menu and Settings share one Sparkle controller. Automatic checks default to daily. Automatic downloads default to off. Turning off checks disables the download control while leaving manual checks available. Sparkle stores the choices on this Mac and reports progress and errors. The app excludes optional system profiling and sends no stack contents in update requests.

A check reads the [latest release’s appcast](https://github.com/mweingartner/hype/releases/latest/download/appcast.xml). Each signed feed identifies `com.hype.app` and links to a ZIP on a specific release. Hype verifies signatures before extraction and rejects installer packages. The signed-feed requirement never expires. See [Sparkle’s security settings](https://sparkle-project.org/documentation/customization/).

Each stable release needs an asset named `appcast.xml`. Manual checks report a retrieval error if it is missing. A branch push or a tag alone cannot deliver an update. Use [GitHub’s latest-release asset convention](https://docs.github.com/en/repositories/releasing-projects-on-github/linking-to-releases) for every stable release.

## Usage

### Install Hype

Download the **Hype-X.Y.Z.dmg** asset from the [latest GitHub release](https://github.com/mweingartner/hype/releases/latest). Quit Hype, open the disk image and drag Hype onto Applications. Eject the disk image, then open Hype from Applications. The ZIP also supports manual installation and remains the Sparkle download.

![Hype and the Applications shortcut in the mounted installer](images/mac-app-updates/installer.png)

### Update Hype

Choose **Hype → Check for Updates…**. When a release is available, choose **Install Update**, then **Install and Relaunch**. Hype follows its normal Mac quit path, including document handling.

For automatic installation, open **Hype → Settings → Updates**, enable automatic checks, then enable **Download updates and install when Hype quits**. A prepared update installs when you quit normally. Open Hype again to use the new version.

![Update preferences with automatic installation enabled](images/mac-app-updates/settings.png)

### Publish a stable release

1. Build on a trusted Apple silicon Mac with Xcode, the Metal toolchain, `diskutil image`, [uv](https://docs.astral.sh/uv/), an authenticated GitHub CLI and a Developer ID Application certificate. The packager runs `dmgbuild` 2.0.0 through `uvx`. Set `HYPE_CODESIGN_IDENTITY` to the full certificate name. Sign in to the matching team in Xcode or set `HYPE_NOTARY_PROFILE` to a saved `notarytool` Keychain profile.
2. Use the existing Sparkle Keychain account `com.hype.app`. Its public key must match `SUPublicEDKey` in [the bundler](../script/build_and_run.sh). Expect macOS to ask for access when the Sparkle tools first sign. Keep a secure backup of the signing key outside the checkout. Never commit it or generate a replacement for an existing feed. See [Sparkle’s signing instructions](https://sparkle-project.org/documentation/).
3. Set [VERSION](../VERSION) to a strictly newer numeric `major.minor.patch` and commit the release. Both bundle version fields use this value. Put the Markdown notes outside the clean checkout or commit them. Run `scripts/mpd-test.sh` and check the app before tagging.
4. To publish, push a matching tag for the release commit and run the following from the clean checkout.

```bash
tag="v$(cat VERSION)"
git tag "$tag"
git push origin "$tag"
scripts/release-mac.sh /path/to/notes.md --publish
```

[The release script](../scripts/release-mac.sh) builds, signs, notarizes and staples the app. It creates a ZIP with framework links intact, embeds the release notes and verifies the signed feed, version, download URL, length and archive signature. See [Sparkle’s publishing guide](https://sparkle-project.org/documentation/publishing/).

Only after the ZIP enclosure is signed and verified does the script create the [disk image](../scripts/create-dmg.sh). It signs and notarizes the DMG separately and staples its ticket. The [installer check](../scripts/verify-dmg.sh) mounts the image read-only, verifies a copy of the app and compares its files and symbolic links with the ZIP. Checksums cover the final downloads.

With a Keychain profile, the script submits each artifact directly through `notarytool`. Without one, [the Xcode workflow](../scripts/notarize-xcode.sh) uses the signed-in team to upload an app archive. To obtain the disk image ticket, it includes the signed DMG in a disposable copy of the app and verifies that the export preserves the DMG bytes. Only the original disk image receives that ticket. The temporary container stays out of the release. See [Apple’s notarization workflow](https://developer.apple.com/documentation/security/customizing-the-notarization-workflow).

Omit `--publish` to prepare assets without a GitHub upload. This still submits the build to Apple for notarization. The script keeps the results in `dist/vX.Y.Z/` and refuses to overwrite an existing directory. To publish an already prepared build, attach all five unchanged assets before marking the release latest.

- `Hype-X.Y.Z.dmg` and `Hype-X.Y.Z.dmg.sha256` for first installation
- `Hype-X.Y.Z.zip` and `Hype-X.Y.Z.zip.sha256` for updates
- `appcast.xml` with the signed ZIP enclosure

After publication, download the DMG and ZIP and run `scripts/verify-dmg.sh /path/to/Hype-X.Y.Z.dmg /path/to/Hype-X.Y.Z.zip`. Download the latest appcast and compare it with the local signed file. Try **Check for Updates…** on a disposable older copy. Confirm the new version at the same path and run `scripts/verify-update-bundle.sh /path/to/Hype.app` from the release checkout. If a release needs correction, issue a higher version.
