# Settings loaded by dmgbuild from the project root.
format = "UDZO"
filesystem = "HFS+"
size = "48M"
files = ["build/OffComms.app", "build/OffComms.driver"]
symlinks = {"Applications": "/Applications", "Audio Drivers": "/Library/Audio/Plug-Ins/HAL"}
icon_locations = {"OffComms.app": (142, 158), "Applications": (478, 158),
                  "OffComms.driver": (142, 308), "Audio Drivers": (478, 308)}
window_rect = ((200, 130), (620, 481))
background = "build/Install.png"
icon = "build/OffComms.app/Contents/Resources/OffComms.icns"
text_size = 13
icon_size = 76
show_status_bar = False
show_toolbar = False
show_sidebar = False
