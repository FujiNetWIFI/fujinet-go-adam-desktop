/*
 * FujiSettingsPanes -- see SettingsPanes.h.
 *
 * Copyright (C) 2026 Thomas Cherryhomes
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

#import "SettingsPanes.h"

#include <string.h>

NSArray<NSString *> *FujiSettingsNames(const char *(*name)(int))
{
    return FujiSettingsCountedNames(name, 256);
}

NSArray<NSString *> *FujiSettingsCountedNames(const char *(*name)(int), int count)
{
    NSMutableArray<NSString *> *names = [NSMutableArray array];
    for (int i = 0; i < count && name(i); i++) [names addObject:@(name(i))];
    return names;
}

@implementation FujiSettingsPanes {
    void *_session;
    const FujiSettingsStore *_store;
    const FujiSettingsPads *_pads;
    const FujiSettingsRoms *_roms;

    NSPopUpButton *_aspect;
    NSButton *_smooth;

    NSPopUpButton *_padList, *_padPlays;
    unsigned _padGeneration;

    NSButton *_external;
    NSTextField *_address;
    NSString *_example;
    NSGridRow *_webNote;

    NSMutableArray<NSTextField *> *_romStates;
}

- (instancetype)initWithSession:(void *)session store:(const FujiSettingsStore *)store
                           pads:(const FujiSettingsPads *)pads
{
    self = [super init];
    if (!self) return nil;
    _session = session;
    _store = store;
    _pads = pads;
    return self;
}

- (NSButton *)helpButton { return [[NSButton alloc] init]; }
- (void)resetBindings {}

- (FujiSettingsForm *)form
{
    return [[FujiSettingsForm alloc] initWithHelpButton:[self helpButton]];
}

/* ---- settings in the store ----------------------------------------------- */

- (int)get:(NSString *)key fallback:(int)def
{
    return _store->getInt(_session, key.UTF8String, def);
}

- (void)set:(NSString *)key value:(int)value
{
    _store->setInt(_session, key.UTF8String, value);
    if ([key isEqual:_aspect.identifier] || [key isEqual:_smooth.identifier]) {
        if (_onDisplay) _onDisplay();
    } else {
        self.wantsRestart = YES;
    }
}

- (NSButton *)box:(NSString *)title key:(NSString *)key fallback:(int)def
{
    NSButton *box = FujiSettingsCheckBox(title, [self get:key fallback:def] != 0,
                                         self, @selector(boxChanged:));
    box.identifier = key;
    return box;
}

- (void)boxChanged:(NSButton *)sender
{
    const BOOL checked = sender.state == NSControlStateValueOn;
    if (sender == _external) _address.enabled = checked;
    [self set:sender.identifier value:checked];
}

- (NSPopUpButton *)popUp:(NSArray<NSString *> *)titles key:(NSString *)key fallback:(int)def
{
    const int value = [self get:key fallback:def];
    NSPopUpButton *popup = FujiSettingsPopUp(titles,
        value >= 0 && value < (int)titles.count ? value : def, self, @selector(popUpChanged:));
    popup.identifier = key;
    return popup;
}

- (void)popUpChanged:(NSPopUpButton *)sender
{
    [self set:sender.identifier value:(int)sender.indexOfSelectedItem];
}

/* ---- the picture and the volume ------------------------------------------ */

- (void)addAspects:(NSArray<NSString *> *)titles key:(NSString *)aspect
            smooth:(NSString *)smooth into:(FujiSettingsForm *)form
{
    _aspect = [self popUp:titles key:aspect fallback:0];
    _smooth = [self box:@"Smooth scaling" key:smooth fallback:0];
    [form addLabel:@"Aspect ratio" control:_aspect];
    [form addLabel:nil control:_smooth];
}

- (void)refreshDisplay
{
    if (!_aspect || !self.built) return;
    const int aspect = [self get:_aspect.identifier fallback:0];
    [_aspect selectItemAtIndex:aspect >= 0 && aspect < _aspect.numberOfItems ? aspect : 0];
    _smooth.state = [self get:_smooth.identifier fallback:0] ? NSControlStateValueOn
                                                             : NSControlStateValueOff;
}

- (void)volumeChanged:(NSSlider *)sender
{
    [self set:@"volume" value:(int)sender.integerValue];
}

- (void)addVolumeInto:(FujiSettingsForm *)form
{
    [form addLabel:@"Volume" control:FujiSettingsSlider([self get:@"volume" fallback:100],
                                                        self, @selector(volumeChanged:))];
}

/* ---- gamepads ------------------------------------------------------------ */

- (void)addPads:(NSArray<NSString *> *)plays label:(NSString *)label into:(FujiSettingsForm *)form
{
    _padList = FujiSettingsPopUp(@[], 0, self, @selector(padSelected:));
    _padPlays = FujiSettingsPopUp(plays, 0, self, @selector(padPlaysChanged:));
    [form addLabel:@"Gamepad" control:_padList];
    [form addLabel:label control:_padPlays];
}

- (void)setPlays:(NSArray<NSString *> *)plays
{
    if ([_padPlays.itemTitles isEqual:plays]) return;
    [_padPlays removeAllItems];
    [_padPlays addItemsWithTitles:plays];
    [self refreshPads];
}

/* "Player 1", in the middle of a line. */
- (NSString *)playsName:(int)port
{
    if (port < 0 || port + 1 >= _padPlays.numberOfItems) return @"unused";
    NSString *title = [_padPlays itemTitleAtIndex:port + 1];
    return [[title substringToIndex:1].lowercaseString
        stringByAppendingString:[title substringFromIndex:1]];
}

- (void)refreshPads
{
    if (!_padList) return;
    const NSInteger keep = _padList.indexOfSelectedItem;
    const int count = _pads->count(_session);
    _padGeneration = _pads->generation(_session);
    [_padList removeAllItems];
    for (int i = 0; i < count; i++) {
        char text[128] = "";
        _pads->name(_session, i, text, sizeof text);
        NSString *title = [NSString stringWithUTF8String:text];
        if (!title.length) title = @"Gamepad";
        if (_pads->port)
            title = [NSString stringWithFormat:@"%@ (%@)", title,
                        [self playsName:_pads->port(_session, i)]];
        /* to the menu, which keeps two of the same name */
        [_padList.menu addItemWithTitle:title action:nil keyEquivalent:@""];
    }
    if (count == 0)
        [_padList addItemWithTitle:@"No gamepads connected"];
    _padList.enabled = count > 0;
    _padPlays.enabled = count > 0;
    [_padList selectItemAtIndex:keep >= 0 && keep < count ? keep : 0];
    [self padSelected:_padList];
}

- (void)padSelected:(id)sender
{
    (void)sender;
    const int pad = (int)_padList.indexOfSelectedItem;
    int port = pad >= 0 && pad < _pads->count(_session) ? _pads->assignment(_session, pad) : -1;
    if (port + 1 >= _padPlays.numberOfItems) port = -1;
    [_padPlays selectItemAtIndex:port < 0 ? 0 : port + 1];
}

- (void)padPlaysChanged:(id)sender
{
    (void)sender;
    const int pad = (int)_padList.indexOfSelectedItem;
    if (pad >= 0 && pad < _pads->count(_session))
        _pads->assign(_session, pad, (int)_padPlays.indexOfSelectedItem - 1);
    [self refreshPads];
    if (_onInput) _onInput();
}

- (void)resetControls:(id)sender
{
    (void)sender;
    [self resetBindings];
    [self refreshPads];
    if (_onControls) _onControls(NO);
}

- (void)openControllers:(id)sender
{
    (void)sender;
    if (_onControls) _onControls(YES);
}

- (void)addControlsInto:(FujiSettingsForm *)form
{
    [form addButtons:@[
        [NSButton buttonWithTitle:@"Open Controllers" target:self action:@selector(openControllers:)],
        [NSButton buttonWithTitle:@"Reset Controls" target:self action:@selector(resetControls:)],
    ]];
    [form addNote:@"Keys and gamepad buttons are mapped in the Controllers window. "
                  @"Reset Controls puts the defaults back."];
}

/* ---- the FujiNet --------------------------------------------------------- */

- (void)addExternal:(NSString *)example into:(FujiSettingsForm *)form
{
    _example = [example copy];
    _external = [self box:@"Use external FujiNet" key:@"fujinet_external" fallback:0];
    _address = FujiSettingsField(@(_store->getStr(_session, "fujinet_external_addr", "")),
                                 example, self, @selector(addressChanged:));
    _address.enabled = _external.state == NSControlStateValueOn;
    [form addLabel:nil control:_external];
    [form addNote:@"Skips the built-in FujiNet and uses another one."];
    [form addLabel:@"Address:port" control:_address];
}

/* Valid text (or none, meaning the example) is saved; anything else is shown in
 * red and not saved. */
- (BOOL)takeAddress
{
    NSString *text = [_address.stringValue stringByTrimmingCharactersInSet:
        NSCharacterSet.whitespaceAndNewlineCharacterSet];
    char host[64];
    int port;
    if (_store->parse(text.UTF8String, host, sizeof host, &port) != 0) {
        _address.textColor = NSColor.systemRedColor;
        return NO;
    }
    _address.textColor = NSColor.controlTextColor;
    if (strcmp(text.UTF8String, _store->getStr(_session, "fujinet_external_addr", "")) != 0) {
        _store->setStr(_session, "fujinet_external_addr", text.UTF8String);
        self.wantsRestart = YES;
    }
    return YES;
}

- (void)addressChanged:(id)sender
{
    (void)sender;
    [self takeAddress];
}

- (BOOL)mayClose
{
    if (!_holdsBadAddress || !_address.enabled || [self takeAddress]) return YES;
    NSAlert *alert = [[NSAlert alloc] init];
    alert.messageText = @"That is not an address:port";
    alert.informativeText = [@"Example: " stringByAppendingString:_example];
    [alert beginSheetModalForWindow:self.window completionHandler:nil];
    return NO;
}

- (void)openWebUI:(id)sender
{
    (void)sender;
    if (_onWebUI) _onWebUI();
}

- (void)addWebUIInto:(FujiSettingsForm *)form
{
    [form addLabel:@"Web UI" control:[NSButton buttonWithTitle:@"Open" target:self
                                                        action:@selector(openWebUI:)]];
    _webNote = [form addNote:@""];
}

- (void)refreshWebUI
{
    if (!_webNote) return;
    const char *url = _store->webUI(_session);
    [FujiSettingsForm setNote:_webNote text:
        _store->external(_session) ? @"The FujiNet is external."
        : _store->running(_session) && url && url[0] ? @(url)
        : @"The FujiNet is not running."];
}

- (void)openSdFolder:(NSButton *)sender
{
    NSURL *folder = [NSURL fileURLWithPath:sender.identifier isDirectory:YES];
    [NSFileManager.defaultManager createDirectoryAtURL:folder withIntermediateDirectories:YES
                                            attributes:nil error:nil];
    [NSWorkspace.sharedWorkspace openURL:folder];
}

- (void)addSdFolder:(const char *)path into:(FujiSettingsForm *)form
{
    if (!path || !path[0]) return;
    NSButton *open = [NSButton buttonWithTitle:@"Open SD Folder" target:self action:@selector(openSdFolder:)];
    open.identifier = @(path);
    [form addLabel:@"SD folder" control:open];
    [form addNote:@(path)];
}

/* ---- whole panes --------------------------------------------------------- */

- (NSView *)audioPaneWithVolume:(BOOL)volume
{
    FujiSettingsForm *form = [self form];
    if (volume) {
        [self addVolumeInto:form];
        [form addNote:@"Applies at once."];
        [form beginGroup];
    }
    [form addLabel:nil control:[self box:@"Enable audio" key:@"enable_audio" fallback:1]];
    [form addNote:@"Restarts the session when this window closes."];
    return form;
}

- (NSView *)fujiNetPane:(NSString *)example
{
    FujiSettingsForm *form = [self form];
    [form addLabel:nil control:[self box:@"Enable FujiNet" key:@"enable_fujinet" fallback:1]];
    [form beginGroup];
    [self addExternal:example into:form];
    [form addNote:@"Where the other FujiNet listens: its [BOIP] port."];
    [form beginGroup];
    [form addNote:@"These restart the session when this window closes."];
    [form beginGroup];
    [self addWebUIInto:form];
    return form;
}

/* ---- ROMs ---------------------------------------------------------------- */

- (void)importFiles:(id)sender { (void)sender; if (_onImport) _onImport(NO); }
- (void)importFolder:(id)sender { (void)sender; if (_onImport) _onImport(YES); }

- (void)addRoms:(const FujiSettingsRoms *)roms path:(const char *)path into:(FujiSettingsForm *)form
{
    _roms = roms;
    _romStates = [NSMutableArray array];
    [form addButtons:@[
        [NSButton buttonWithTitle:@"Import\u2026" target:self action:@selector(importFiles:)],
        [NSButton buttonWithTitle:@"Import a Folder\u2026" target:self action:@selector(importFolder:)],
    ]];
    if (path) [form addNote:[NSString stringWithFormat:@"Kept in %s", path]];
    NSString *group = nil;
    for (int i = 0; i < roms->count(); i++) {
        NSString *next = roms->group(i) ? @(roms->group(i)) : nil;
        if (next.length && ![next isEqual:group]) [form addHeading:next];
        group = next;
        [_romStates addObject:[form addStatus:roms->name(i) ? @(roms->name(i)) : @""]];
    }
}

- (void)refreshRoms
{
    if (!self.built) return;
    for (NSUInteger i = 0; i < _romStates.count; i++)
        _romStates[i].stringValue = _roms->available(_session, (int)i) ? @"Imported"
                                                                       : @"Not imported";
}

/* ---- the window's -------------------------------------------------------- */

- (void)panesBuilt
{
    [self refreshPads];
    [self refreshWebUI];
    [self refreshRoms];
}

- (void)tick
{
    if (_padList && _pads->generation(_session) != _padGeneration) [self refreshPads];
    [self refreshWebUI];
}
@end
