"""Loaded only by the opt-in wxGTK glass launcher, never installed globally."""
import os

if os.environ.get('HYPR_WXGTK_GLASS') == '1':
    from wxgtk_glass import install
    install()
