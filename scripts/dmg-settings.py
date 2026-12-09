# dmgbuild settings for the release disk image (used by scripts/build.sh --notarize).
# dmgbuild writes Finder's window layout directly, so no Finder scripting is needed.
import os.path

app = defines["app"]
app_name = os.path.basename(app)

files = [app]
symlinks = {"Applications": "/Applications"}
icon = defines.get("volume_icon")          # the disk's own icon in Finder
background = defines["background"]         # background.png; background@2x.png is picked up too

window_rect = ((200, 140), (660, 400))
default_view = "icon-view"
icon_size = 128
text_size = 13
icon_locations = {app_name: (180, 190), "Applications": (480, 190)}
show_status_bar = False
show_tab_view = False
show_toolbar = False
show_pathbar = False
show_sidebar = False

format = "ULFO"
filesystem = "HFS+"
