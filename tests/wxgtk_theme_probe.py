#!/usr/bin/env python3
"""Live compatibility checks: python tests/wxgtk_theme_probe.py.

Uses real wxPython controls and hidden native windows; requires a display.
"""
import sys
import unittest
from pathlib import Path

import wx
import wx.aui
import wx.html

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'apps/theme/wxgtk'))
from wxgtk_glass import install


class WxThemeTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        install()
        cls.app = wx.App(False)

    def setUp(self):
        self.frame = wx.Frame(None)

    def tearDown(self):
        self.frame.Destroy()
        self.app.ProcessPendingEvents()

    def assert_black(self, colour):
        self.assertEqual(tuple(colour)[:3], (0, 0, 0))

    def assert_light(self, colour):
        self.assertGreater(min(tuple(colour)[:3]), 230)

    def test_hardcoded_panel_and_label_colors_follow_theme(self):
        panel = wx.Panel(self.frame)
        label = wx.StaticText(panel, label='Legacy black text')
        panel.SetBackgroundColour(wx.WHITE)
        label.SetForegroundColour(wx.BLACK)
        self.assert_black(panel.GetBackgroundColour())
        self.assert_light(label.GetForegroundColour())

    def test_late_created_dialogs_and_popups_follow_theme(self):
        for kind in (wx.Dialog, wx.PopupWindow):
            with self.subTest(kind=kind.__name__):
                window = kind(self.frame)
                window.SetBackgroundColour(wx.WHITE)
                window.SetForegroundColour(wx.BLACK)
                self.app.ProcessPendingEvents()
                self.assert_black(window.GetBackgroundColour())
                self.assert_light(window.GetForegroundColour())
                window.Destroy()

    def test_html_panel_replaces_light_body_and_preserves_document(self):
        html = wx.html.HtmlWindow(self.frame)
        html.SetPage('<body bgcolor="white" text="black"><b>Warning</b></body>')
        self.assert_black(html.GetBackgroundColour())
        self.assertIn('Warning', html.ToText())

    def test_dock_headers_and_sashes_follow_palette(self):
        manager = wx.aui.AuiManager(self.frame)
        try:
            art = manager.GetArtProvider()
            for role in ('BACKGROUND', 'SASH', 'ACTIVE_CAPTION',
                         'INACTIVE_CAPTION_GRADIENT'):
                self.assert_black(art.GetColour(getattr(
                    wx.aui, 'AUI_DOCKART_' + role + '_COLOUR')))
            self.assert_light(art.GetColour(wx.aui.AUI_DOCKART_INACTIVE_CAPTION_TEXT_COLOUR))
        finally:
            manager.UnInit()

    def test_install_is_idempotent(self):
        before = wx.Window.SetBackgroundColour
        install()
        self.assertIs(wx.Window.SetBackgroundColour, before)

    def test_legacy_fractional_positions_do_not_collapse_to_zero(self):
        label = wx.StaticText(self.frame, label='Category')
        label.SetPosition((80.5, 47))
        self.assertEqual(tuple(label.GetPosition()), (80, 47))


if __name__ == '__main__':
    unittest.main(verbosity=2)
