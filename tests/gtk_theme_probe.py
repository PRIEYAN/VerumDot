#!/usr/bin/env python3
"""Optional live GTK3 theme checks: python tests/gtk_theme_probe.py.

Needs PyGObject and a display. Uses hidden widgets and application-priority
colour overrides to reproduce wxGTK's light panels and black labels.
"""
import unittest
import warnings
from pathlib import Path

import gi

gi.require_version('Gtk', '3.0')
gi.require_version('Gdk', '3.0')
from gi.repository import Gdk, Gtk




class LegacyPanel(Gtk.Fixed):
    __gtype_name__ = 'VerumThemeLegacyPanel'


LegacyPanel.set_css_name('widget')


class ThemeTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        if not Gtk.init_check([])[0]:
            raise unittest.SkipTest('A GTK display is required')
        cls.application = Gtk.CssProvider()
        cls.application.load_from_data(b'''
            widget.legacy-panel { background-color: #ffffff; }
            label.legacy-label { color: #000000; background-color: #ffffff; }
        ''')
        screen = Gdk.Screen.get_default()
        Gtk.StyleContext.add_provider_for_screen(
            screen, cls.application, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION)
        cls.theme = Gtk.CssProvider()
        cls.errors = []
        cls.theme.connect('parsing-error', lambda p, s, e: cls.errors.append(str(e)))
        cls.theme.load_from_path(str(Path(__file__).resolve().parents[1] /
                                     'apps/theme/gtk-3.0/gtk.css'))
        Gtk.StyleContext.add_provider_for_screen(
            screen, cls.theme, Gtk.STYLE_PROVIDER_PRIORITY_USER)

    def setUp(self):
        self.window = Gtk.Window()
        self.panel = LegacyPanel()
        self.panel.get_style_context().add_class('legacy-panel')
        self.window.add(self.panel)
        self.label = Gtk.Label(label='Application-provided black-on-white label')
        self.label.get_style_context().add_class('legacy-label')
        self.panel.put(self.label, 0, 0)

    def tearDown(self):
        self.window.destroy()

    def colors(self, widget, state=Gtk.StateFlags.NORMAL):
        style = widget.get_style_context()
        with warnings.catch_warnings():
            warnings.simplefilter('ignore', DeprecationWarning)
            return style.get_color(state), style.get_background_color(state)

    def assert_black(self, color):
        self.assertLess(max(color.red, color.green, color.blue), 0.02)

    def assert_white(self, color):
        self.assertGreater(min(color.red, color.green, color.blue), 0.85)

    def test_stylesheet_parses(self):
        self.assertEqual(self.errors, [])

    def test_main_window_has_translucent_black_background(self):
        fg, bg = self.colors(self.window)
        self.assert_black(bg)
        self.assertGreater(bg.alpha, 0.45)
        self.assertLess(bg.alpha, 1)
        self.assert_white(fg)

    def test_legacy_white_panel_reveals_window_glass(self):
        _, bg = self.colors(self.panel)
        self.assertLess(bg.alpha, 0.1)

    def test_legacy_label_has_readable_text_and_no_white_rectangle(self):
        fg, bg = self.colors(self.label)
        self.assert_white(fg)
        self.assertLess(bg.alpha, 0.1)

    def test_message_and_file_dialogs_have_translucent_black_backgrounds(self):
        for dialog in (Gtk.MessageDialog(), Gtk.FileChooserDialog()):
            with self.subTest(type=type(dialog).__name__):
                fg, bg = self.colors(dialog)
                self.assert_black(bg)
                self.assertGreater(bg.alpha, 0.6)
                self.assertLess(bg.alpha, 1)
                self.assert_white(fg)
            dialog.destroy()

    def test_menu_popover_and_tooltip_have_dark_readable_surfaces(self):
        tooltip = Gtk.Window(type=Gtk.WindowType.POPUP)
        tooltip.get_style_context().add_class('tooltip')
        for popup in (Gtk.Menu(), Gtk.Popover(), tooltip):
            with self.subTest(type=type(popup).__name__):
                fg, bg = self.colors(popup)
                self.assert_black(bg)
                self.assertGreater(bg.alpha, 0.8)
                self.assertLess(bg.alpha, 1)
                self.assert_white(fg)
            popup.destroy()

    def test_selected_row_and_child_label_have_readable_inverted_text(self):
        row = Gtk.ListBoxRow()
        label = Gtk.Label(label='Selected item')
        row.add(label)
        self.panel.put(row, 0, 30)
        row.set_state_flags(Gtk.StateFlags.SELECTED, False)
        fg, bg = self.colors(row, Gtk.StateFlags.SELECTED)
        self.assert_white(bg)
        self.assertGreater(bg.alpha, 0.8)
        self.assert_black(fg)
        self.assert_black(self.colors(label, label.get_state_flags())[0])

    def test_disabled_button_is_visually_distinct(self):
        button = Gtk.Button(label='Unavailable')
        self.panel.put(button, 0, 60)
        button.set_sensitive(False)
        fg, _ = self.colors(button, Gtk.StateFlags.INSENSITIVE)
        self.assertLess(fg.alpha * max(fg.red, fg.green, fg.blue), 0.65)


if __name__ == '__main__':
    unittest.main(verbosity=2)
