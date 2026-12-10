# ~/.config/quisk/quisk_conf.py
# Station-wide settings not stored in quisk_settings.json
# (GUI radio, audio, and serial PTT/CW settings live in quisk_settings.json)
import os
import quisk as _quisk_pkg

# Keep quisk_settings.json and Quisk data files inside ~/.config/quisk/
settings_file_path = os.path.expanduser("~/.config/quisk/quisk_settings.json")

# Waterfall & Panadapter visual defaults
waterfall_y_scale = 80
waterfall_y_zero = 40
graph_y_scale = 100
graph_y_zero = 0
graph_refresh = 20

_pkg_help = os.path.join(os.path.dirname(_quisk_pkg.__file__), "help.html")
if os.path.exists(_pkg_help):
    help_file_name = _pkg_help
