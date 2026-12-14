# Settings loaded by dmgbuild from the project root.
format = "UDZO"
filesystem = "HFS+"
size = "48M"
files = ["build/TurnOff.app", "build/TurnOff.driver"]
symlinks = {"Applications": "/Applications", "Audio Drivers": "/Library/Audio/Plug-Ins/HAL"}
icon_locations = {"TurnOff.app": (142, 158), "Applications": (478, 158),
                  "TurnOff.driver": (142, 308), "Audio Drivers": (478, 308)}
window_rect = ((200, 130), (620, 481))
background = "build/Install.png"
icon = "build/TurnOff.app/Contents/Resources/TurnOff.icns"
text_size = 13
icon_size = 76
show_status_bar = False
show_toolbar = False
show_sidebar = False
