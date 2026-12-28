/*
 * AdamSettingsWindow -- see SettingsWindow.h.
 *
 * Same keys, defaults and order as the other frontends' Preferences (and the
 * Android app's), so a machine configured in one comes up the same in another.
 * The picture and the controller a gamepad plays on apply at once; everything
 * else restarts the session when the window closes.
 *
 * Copyright (C) 2026 Thomas Cherryhomes
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

#import "SettingsWindow.h"

#import "help/HelpWindow.h"

FUJI_SETTINGS_STORE(store, adamsession);
FUJI_SETTINGS_PADS(pads, adamsession);

@implementation AdamSettingsWindow {
    adamsession *_session;
}

+ (NSArray<NSString *> *)paneNames
{
    return @[ @"Machine", @"Display", @"Input", @"FujiNet" ];
}

- (instancetype)initWithSession:(adamsession *)session
{
    self = [super initWithSession:session store:&store pads:&pads];
    if (!self) return nil;
    _session = session;
    return self;
}

- (NSButton *)helpButton { return AdamHelpButton(nil); }
- (void)setHelpContext:(NSString *)context { AdamSetHelpContext(self.window, context); }
- (void)resetBindings { adamsession_bindings_reset(_session); }

- (NSView *)buildMachinePane
{
    FujiSettingsForm *form = [self form];
    [form addLabel:@"Machine" control:[self popUp:@[ @"ADAM (computer)", @"ColecoVision (game)" ]
                                              key:@"machine" fallback:0]];
    [form addLabel:@"Palette" control:[self popUp:@[ @"Default (TMS9928)", @"Palette 2",
                                                     @"Palette 3", @"Palette 4" ]
                                              key:@"palette" fallback:0]];
    [form beginGroup];
    [form addLabel:@"Expansion module" control:[self popUp:@[
        @"None", @"Roller controller (mouse)", @"Roller controller (joystick)",
        @"Driving module (joystick)", @"Driving module (mouse)",
        @"Super Action speed roller, both ports (mouse)", @"Speed roller, port 1 (mouse)",
        @"Speed roller, port 2 (mouse)" ] key:@"expansion" fallback:0]];
    [form addLabel:@"Joystick mode" control:[self popUp:@[
        @"No joystick", @"Both ports", @"Port 2 only", @"Port 1 only" ]
                                                    key:@"joystick_mode" fallback:1]];
    [form addLabel:nil control:[self box:@"Swap joystick buttons" key:@"swap_buttons" fallback:0]];
    [form addLabel:nil control:[self box:@"Reverse keypad" key:@"reverse_keypad" fallback:0]];
    [form beginGroup];
    [form addNote:@"These restart the session when this window closes."];
    return form;
}

- (NSView *)buildDisplayPane
{
    FujiSettingsForm *form = [self form];
    [self addAspects:@[ @"Square pixels (256:212)", @"TV (4:3)", @"Integer scale" ]
                 key:@"aspect_mode" smooth:@"smooth_scaling" into:form];
    [form addNote:@"These apply at once."];
    return form;
}

- (NSView *)buildInputPane
{
    FujiSettingsForm *form = [self form];
    [form addLabel:nil control:[self box:@"Enable gamepads" key:@"enable_gamepad" fallback:1]];
    [form addNote:@"Restarts the session when this window closes."];
    [form beginGroup];
    [self addPads:@[ @"Automatic", @"Controller 1", @"Controller 2" ] label:@"Plays on" into:form];
    [form addNote:@"Applies at once."];
    [form beginGroup];
    [self addControlsInto:form];
    return form;
}

- (NSView *)buildFujiNetPane
{
    FujiSettingsForm *form = [self form];
    [self addExternal:@"0.0.0.0:65216" into:form];
    [form addNote:@"Where this app listens. The other FujiNet connects to it: set its [BOIP] host "
                  @"and port to match."];
    [form beginGroup];
    [form addNote:@"These restart the session when this window closes."];
    [form beginGroup];
    [self addWebUIInto:form];
    return form;
}

- (NSView *)buildPane:(NSString *)name
{
    if ([name isEqual:@"Machine"]) return [self buildMachinePane];
    if ([name isEqual:@"Display"]) return [self buildDisplayPane];
    if ([name isEqual:@"Input"]) return [self buildInputPane];
    return [self buildFujiNetPane];
}
@end
