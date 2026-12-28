/*
 * What every app's settings_test shares: each pane is laid out cleanly --
 * nothing cut off, overlapping, ambiguous or off the common edge -- and the
 * window keeps its top edge still from pane to pane.
 *
 * The same file in every FujiNet Go desktop: nothing here is about one machine.
 *
 * Copyright (C) 2026 Thomas Cherryhomes
 * SPDX-License-Identifier: GPL-3.0-or-later
 */
#pragma once

#import "SettingsShell.h"

void check(BOOL good, NSString *what);
/* As a click would: the first pop-up offering title, or the checkbox called
 * title. NO if there is none, or it is hidden or disabled. */
BOOL choose(NSView *pane, NSString *title);
BOOL toggle(NSView *pane, NSString *title);
/* The first field that takes text, typed into and left. */
BOOL enterText(NSView *pane, NSString *text);
/* Whether the pane shows this text. */
BOOL shows(NSView *pane, NSString *text);

/* Every pane, in the window or by itself; variant names the machine in what
 * is reported and in the pictures. */
void checkPanes(FujiSettingsShell *settings, BOOL window, NSString *folder, NSString *variant);

/* window is NO where AppKit has none to give; config and data are fresh
 * folders for the session. */
typedef void (*SettingsTest)(BOOL window, NSString *config, NSString *data, NSString *folder);

/*   settings_test [folder]     also saves each pane as a PNG, light and dark
 *
 * With nobody logged in at the screen (the CI machine), a window may not be
 * possible: then the test runs with window NO. Exits 77 (skipped) if AppKit
 * cannot do even that. */
int settingsTestMain(int argc, const char *argv[], SettingsTest test);
