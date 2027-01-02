# Packaging and publication

Give the signed, stapled app to both packagers. Create the disk image only after the feed generator has finished. A separate verification step mounts the final image read-only, checks the shortcut, compares the app with the archive payload and verifies code signatures and notarization. Include checksums for both downloads. Keep the v2.0.1 tag, feed and ZIP intact when adding the installer.

## Conditions for Builder

- Require Developer ID signatures and Apple notarization for both app and disk image before publishing.
- Fail closed on payload differences, missing links, signature or ticket failures. Keep credentials in Keychain.
- Never write to Applications during packaging or run code from user stacks.
