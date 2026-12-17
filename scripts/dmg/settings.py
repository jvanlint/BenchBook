# dmgbuild settings for BenchBook's disk image. release.sh passes:
#   -D app=<path to the stapled BenchBook.app>
#   -D background=<path to background.tiff>
# The window and icon positions match the arrow in background.swift.

app = defines["app"]  # noqa: F821 (dmgbuild provides defines)

format = "UDZO"
filesystem = "HFS+"
files = [app]
symlinks = {"Applications": "/Applications"}
hide_extension = ["BenchBook.app"]

background = defines["background"]  # noqa: F821
window_rect = ((200, 200), (640, 400))
default_view = "icon-view"
show_status_bar = False
show_tab_view = False
show_toolbar = False
show_pathbar = False
show_sidebar = False

icon_size = 128
text_size = 13
arrange_by = None
icon_locations = {
    "BenchBook.app": (170, 190),
    "Applications": (470, 190),
}
