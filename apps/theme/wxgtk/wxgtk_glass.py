"""Opt-in wxPython GTK theme compatibility, used by wxgtk-glass-launch.sh.

wx disables native theming after Set{Back,Fore}groundColour. Legacy apps
then paint cached light colours directly, bypassing GTK user CSS. Map these
colours to the shared palette across the application's hierarchy instead of
patching individual dialogs or changing system-installed application code.
"""
import re


def install():
    import wx
    import wx.html
    import wx.aui

    if getattr(wx, '_hypr_glass_installed', False) or 'gtk3' not in wx.PlatformInfo:
        return
    wx._hypr_glass_installed = True
    set_bg = wx.Window.SetBackgroundColour
    set_fg = wx.Window.SetForegroundColour

    def background(window, colour):
        changed = set_bg(window, wx.Colour(0, 0, 0))
        return changed

    def foreground(window, colour):
        changed = set_fg(window, wx.Colour(242, 242, 242))
        return changed

    wx.Window.SetBackgroundColour = background
    wx.Window.SetForegroundColour = foreground

    # Old Python 2 layouts pass division results as coordinates. Current
    # wxPython silently converts fractional coordinates to zero, stacking
    # category icons and labels. Normalise tuples before the native call.
    set_position = wx.Window.SetPosition

    def position(window, point):
        if isinstance(point, (tuple, list)):
            point = tuple(int(value) for value in point)
        return set_position(window, point)

    wx.Window.SetPosition = position

    # Native C++ controls can initialise colours without calling Python's
    # setters. Window-create events cover these and windows created later.
    class ThemeFilter(wx.EventFilter):
        def FilterEvent(self, event):
            if event.GetEventType() == wx.EVT_WINDOW_CREATE.typeId:
                window = event.GetEventObject()
                wx.CallAfter(self.restyle, window)
            return self.Event_Skip

        def restyle(self, window):
            if window and not window.IsBeingDeleted():
                background(window, None)
                foreground(window, None)
                window.Refresh(False)

    wx._hypr_glass_filter = ThemeFilter()
    wx.EvtHandler.AddFilter(wx._hypr_glass_filter)

    # wxHtmlWindow draws its own document; CSS cannot recolour its canvas.
    # Keep document text/links readable, preserving warning fonts and images.
    set_page = wx.html.HtmlWindow.SetPage
    body = '<body bgcolor="#000000" text="#f2f2f2" link="#ffffff" vlink="#ffffff">'

    def page(window, source):
        if re.search(r'<body\b', source, re.I):
            source = re.sub(r'<body\b[^>]*>', lambda _: body, source, count=1, flags=re.I)
        else:
            source = body + source + '</body>'
        return set_page(window, source)

    wx.html.HtmlWindow.SetPage = page

    # Dock captions, gradients and sashes are painted by wxAUI, not GTK.
    manager_init = wx.aui.AuiManager.__init__

    def manager(manager, *args, **kwargs):
        manager_init(manager, *args, **kwargs)
        art = manager.GetArtProvider()
        for name in ('BACKGROUND', 'SASH', 'ACTIVE_CAPTION',
                     'ACTIVE_CAPTION_GRADIENT', 'INACTIVE_CAPTION',
                     'INACTIVE_CAPTION_GRADIENT'):
            art.SetColour(getattr(wx.aui, 'AUI_DOCKART_' + name + '_COLOUR'), wx.BLACK)
        for name in ('ACTIVE_CAPTION_TEXT', 'INACTIVE_CAPTION_TEXT'):
            art.SetColour(getattr(wx.aui, 'AUI_DOCKART_' + name + '_COLOUR'),
                          wx.Colour(242, 242, 242))
        for name in ('BORDER', 'GRIPPER'):
            art.SetColour(getattr(wx.aui, 'AUI_DOCKART_' + name + '_COLOUR'),
                          wx.Colour(48, 48, 48))

    wx.aui.AuiManager.__init__ = manager
