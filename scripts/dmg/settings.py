"""Finder layout for dmgbuild. Both inputs come from the release packager."""

format = "UDZO"
# Let Finder decide whether to show .app. Forcing a hidden extension writes
# com.apple.FinderInfo to the signed app and breaks strict signature checks.
files = [defines["app"]]
symlinks = {"Applications": "/Applications"}
icon = defines["app"] + "/Contents/Resources/AppIcon.icns"
background = defines["background"]
window_rect = ((180, 160), (640, 332))
icon_size = 128
text_size = 14
icon_locations = {"Hype.app": (148, 160), "Applications": (492, 160)}
