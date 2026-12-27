# Settings for dmgbuild.
import os

app = defines['app']
files = [app]
symlinks = {'Applications': '/Applications'}
icon = os.path.join(app, 'Contents/Resources/AppIcon.icns')
background = 'release/background.tiff'
window_rect = ((300, 300), (720, 480))
default_view = 'icon-view'
show_status_bar = show_tab_view = show_toolbar = show_pathbar = show_sidebar = False
icon_size = 128
text_size = 13
icon_locations = {'kirp.app': (150, 178), 'Applications': (570, 178)}
format = 'ULMO'
