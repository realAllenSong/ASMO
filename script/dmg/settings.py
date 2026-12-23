# dmgbuild settings: the disk image's window (see script/dmg.sh).
app = defines["app"]
files = [app]
symlinks = {"Applications": "/Applications"}
background = defines["background"]
icon = defines["icon"]
format = "UDZO"
filesystem = "APFS"
window_rect = ((200, 180), (640, 420))
default_view = "icon-view"
show_status_bar = show_tab_view = show_toolbar = show_pathbar = show_sidebar = False
icon_size = 116
text_size = 13
icon_locations = {"ASMO.app": (170, 210), "Applications": (470, 210)}
