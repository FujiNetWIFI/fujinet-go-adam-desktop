/*
 * FujiSettingsPanes -- the parts of the panes that every machine has: settings
 * kept in the session's store, the picture, the gamepads, the FujiNet and the
 * imported ROMs. The app's SettingsWindow is a subclass that adds its own rows.
 *
 * The same file in every FujiNet Go desktop: nothing here is about one machine.
 *
 * Copyright (C) 2026 Thomas Cherryhomes
 * SPDX-License-Identifier: GPL-3.0-or-later
 */
#pragma once

#import "SettingsForm.h"
#import "SettingsShell.h"

/* The session's calls, which have the same shape in every app. The macros
 * below fill these in from the prefix of the session's functions. */
typedef struct {
    int (*getInt)(void *session, const char *key, int def);
    void (*setInt)(void *session, const char *key, int value);
    const char *(*getStr)(void *session, const char *key, const char *def);
    void (*setStr)(void *session, const char *key, const char *value);
    int (*parse)(const char *text, char *host, int size, int *port);
    int (*external)(void *session);
    int (*running)(void *session);
    const char *(*webUI)(void *session);
} FujiSettingsStore;

typedef struct {
    int (*count)(void *session);
    unsigned (*generation)(void *session);
    int (*name)(void *session, int pad, char *text, int size);
    int (*assignment)(void *session, int pad);
    void (*assign)(void *session, int pad, int port);
    int (*port)(void *session, int pad);            /* NULL: not told */
} FujiSettingsPads;

typedef struct {
    int (*count)(void);
    const char *(*group)(int rom);
    const char *(*name)(int rom);
    int (*available)(void *session, int rom);
} FujiSettingsRoms;

#define FUJI_SETTINGS_STORE(var, prefix) \
    static int var##GetInt(void *session, const char *key, int def) \
        { return prefix##_get_int(session, key, def); } \
    static void var##SetInt(void *session, const char *key, int value) \
        { prefix##_set_int(session, key, value); } \
    static const char *var##GetStr(void *session, const char *key, const char *def) \
        { return prefix##_get_str(session, key, def); } \
    static void var##SetStr(void *session, const char *key, const char *value) \
        { prefix##_set_str(session, key, value); } \
    static int var##Parse(const char *text, char *host, int size, int *port) \
        { return prefix##_parse_hostport(text, host, size, port); } \
    static int var##External(void *session) { return prefix##_fujinet_external(session); } \
    static int var##Running(void *session) { return prefix##_fujinet_running(session); } \
    static const char *var##WebUI(void *session) { return prefix##_fujinet_webui_url(session); } \
    static const FujiSettingsStore var = { var##GetInt, var##SetInt, var##GetStr, var##SetStr, \
        var##Parse, var##External, var##Running, var##WebUI }

#define FUJI_SETTINGS_PADS_NO_PORT(var, prefix, portOf) \
    static int var##Count(void *session) { return prefix##_gamepad_count(session); } \
    static unsigned var##Generation(void *session) { return prefix##_gamepad_generation(session); } \
    static int var##Name(void *session, int pad, char *text, int size) \
        { return prefix##_gamepad_name(session, pad, text, size); } \
    static int var##Assignment(void *session, int pad) \
        { return prefix##_gamepad_assignment(session, pad); } \
    static void var##Assign(void *session, int pad, int port) \
        { prefix##_gamepad_assign(session, pad, port); } \
    static const FujiSettingsPads var = { var##Count, var##Generation, var##Name, \
        var##Assignment, var##Assign, portOf }

#define FUJI_SETTINGS_PADS(var, prefix) \
    static int var##Port(void *session, int pad) \
        { return prefix##_gamepad_effective_port(session, pad); } \
    FUJI_SETTINGS_PADS_NO_PORT(var, prefix, var##Port)

#define FUJI_SETTINGS_ROMS(var, prefix) \
    static int var##Count(void) { return prefix##_rom_item_count(); } \
    static const char *var##Group(int rom) \
        { return prefix##_rom_item(rom) ? prefix##_rom_item(rom)->group : NULL; } \
    static const char *var##Name(int rom) \
        { return prefix##_rom_item(rom) ? prefix##_rom_item(rom)->name : NULL; } \
    static int var##Available(void *session, int rom) \
        { return prefix##_rom_item_available(session, rom); } \
    static const FujiSettingsRoms var = { var##Count, var##Group, var##Name, var##Available }

/* Every name a session lists until the first NULL. */
NSArray<NSString *> *FujiSettingsNames(const char *(*name)(int));
/* ... or of a list that has a name for any number: its first count. */
NSArray<NSString *> *FujiSettingsCountedNames(const char *(*name)(int), int count);

@interface FujiSettingsPanes : FujiSettingsShell

/* The aspect ratio or the smoothing changed: the picture follows at once. */
@property (nonatomic, copy) void (^onDisplay)(void);
/* YES: open the Controllers window. NO: the default controls were restored. */
@property (nonatomic, copy) void (^onControls)(BOOL open);
/* What a gamepad or a port drives changed: the Controllers window follows. */
@property (nonatomic, copy) void (^onInput)(void);
@property (nonatomic, copy) void (^onWebUI)(void);
/* An Import button: asks for files, or a folder, and imports them. */
@property (nonatomic, copy) void (^onImport)(BOOL folder);

/* The View menu, or an import, changed what is shown. */
- (void)refreshDisplay;
- (void)refreshRoms;

/* ---- for the subclass ---- */

- (instancetype)initWithSession:(void *)session store:(const FujiSettingsStore *)store
                           pads:(const FujiSettingsPads *)pads;     /* NULL: none */
/* To override: the app's round Help button. */
- (NSButton *)helpButton;
- (FujiSettingsForm *)form;
- (int)get:(NSString *)key fallback:(int)def;

/* Every control below ends here. As it stands a setting is stored and waits
 * for the window to close; the picture's apply at once. An app overrides it
 * for what its session takes at once, and passes on the rest. */
- (void)set:(NSString *)key value:(int)value;
/* To override: every key and button back to its default. */
- (void)resetBindings;

/* A checkbox, and a pop-up whose items are the values from 0. */
- (NSButton *)box:(NSString *)title key:(NSString *)key fallback:(int)def;
- (NSPopUpButton *)popUp:(NSArray<NSString *> *)titles key:(NSString *)key fallback:(int)def;

- (void)addAspects:(NSArray<NSString *> *)titles key:(NSString *)aspect
            smooth:(NSString *)smooth into:(FujiSettingsForm *)form;
- (void)addVolumeInto:(FujiSettingsForm *)form;
/* plays is what a gamepad may drive, "Automatic" first; label names that. */
- (void)addPads:(NSArray<NSString *> *)plays label:(NSString *)label into:(FujiSettingsForm *)form;
/* What a gamepad may drive changed with the machine. */
- (void)setPlays:(NSArray<NSString *> *)plays;
- (void)refreshPads;
/* Open Controllers, and Reset Controls. */
- (void)addControlsInto:(FujiSettingsForm *)form;
/* Use external FujiNet, its address, and example as the empty field shows it. */
- (void)addExternal:(NSString *)example into:(FujiSettingsForm *)form;
- (void)addWebUIInto:(FujiSettingsForm *)form;
/* The folder CONFIG's SD host serves, and a button that opens it. */
- (void)addSdFolder:(const char *)path into:(FujiSettingsForm *)form;
/* Two whole panes: the volume, where the machine has one, and audio on or off;
 * and the built-in FujiNet on or off, an external one and the Web UI. */
- (NSView *)audioPaneWithVolume:(BOOL)volume;
- (NSView *)fujiNetPane:(NSString *)example;
/* A line for each image under its group, and the Import buttons. */
- (void)addRoms:(const FujiSettingsRoms *)roms path:(const char *)path into:(FujiSettingsForm *)form;
/* An address that is not one keeps the window open. */
@property (nonatomic) BOOL holdsBadAddress;
@end
