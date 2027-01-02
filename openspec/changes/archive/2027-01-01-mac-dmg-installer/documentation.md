---
type: guide
title: Mac disk image installer
description: Package the signed Mac editor for installation while keeping Sparkle on the ZIP.
updated: 2027-01-01
---

# Mac disk image installer

## Purpose

Offer a signed and notarized disk image for a first install alongside the automatic update package.

## Value

Finder makes the destination clear, and people can install Hype without a package installer or a script.

## Scope

The release contains an Apple silicon app, a DMG and a ZIP containing that same app, checksums for each download and a signed appcast. The appcast still selects the ZIP.

## Functional details

The packager assembles the DMG after signing and checking the ZIP enclosure. The image gets a separate Developer ID signature, Apple notarization ticket and checksum. The release script mounts the image read-only, checks the Applications link, copies the editor and compares its files and symbolic links with the unzipped application. A failed check stops publication.

## Usage

Open the DMG, drag Hype to Applications and eject the volume. For production builds use the release instructions in [Mac updates](../../../../docs/mac-app-updates.md).
