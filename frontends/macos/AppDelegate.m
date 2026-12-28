/*
 * AppDelegate: builds the menu bar and main window, owns the session
 * lifecycle, and hosts the FujiNet configuration (WKWebView) and console
 * log windows. Mirrors the GTK/Qt frontends over the same adamsession API,
 * with the native debugger window in debugger/DebuggerWindow.m.
 *
 * Copyright (C) 2026 Thomas Cherryhomes
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

#import "AppDelegate.h"

#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <WebKit/WebKit.h>

#import "DisplayView.h"
#import "KeyForward.h"
#import "debugger/DebuggerWindow.h"
#import "help/HelpWindow.h"
#import "SettingsWindow.h"
#import "controllers/ControllersWindow.h"

#include <stdlib.h>

/* How long a gamepad connect/disconnect or reset message stays over the
 * picture. */
#define TOAST_SECONDS 3.0

static NSArray<UTType *> *typesForExtensions(NSArray<NSString *> *exts)
{
    NSMutableArray<UTType *> *types = [NSMutableArray array];
    for (NSString *ext in exts) {
        UTType *t = [UTType typeWithFilenameExtension:ext];
        if (t)
            [types addObject:t];
    }
    return types;
}

@interface AppDelegate () <NSWindowDelegate, WKUIDelegate>
@end

@implementation AppDelegate {
    adamsession *_session;
    NSWindow *_window;
    DisplayView *_display;
    id<NSObject> _activity;          /* no App Nap, no timer coalescing while we run */
    NSWindow *_configWindow;
    NSWindow *_logWindow;
    NSTextView *_logView;
    NSTimer *_logTimer;
    AdamSettingsWindow *_settings;
    BOOL _terminating;

    ADAMControllersWindow *_controllers;
    NSTextField *_toast;             /* over the picture, fades */
    unsigned _toastGeneration;       /* the pad generation already toasted */
    NSUInteger _toastSerial;
    NSTimer *_sysactTimer;           /* console actions a gamepad posted, pad toasts */
    id _keyMonitor;                  /* F9 in the machine window */
}

- (instancetype)initWithSession:(adamsession *)session
{
    self = [super init];
    if (self)
        _session = session;
    return self;
}

/* ---- session helpers ------------------------------------------------------ */

- (void)restartSession
{
    if (_terminating) return;
    adamsession_stop(_session);
    adamsession_start_opts opts;
    adamsession_default_opts(_session, &opts);
    opts.enable_gamepad = adamsession_get_int(_session, "enable_gamepad", 1);
    if (adamsession_start(_session, &opts) != 0)
        NSLog(@"session restart: %s", adamsession_last_error(_session));
}

- (void)applyDisplaySettings
{
    [_display setAspectMode:adamsession_get_int(_session, "aspect_mode", 0)];
    [_display setSmooth:adamsession_get_int(_session, "smooth_scaling", 0)];
}

/* ---- actions -------------------------------------------------------------- */

- (void)resetAdam:(id)sender
{
    (void)sender;
    adamsession_reset(_session, 0);
}

- (void)resetGame:(id)sender
{
    (void)sender;
    adamsession_reset(_session, 1);
}

- (void)importMedia:(id)sender
{
    (void)sender;
    NSOpenPanel *panel = [NSOpenPanel openPanel];
    panel.title = @"Import Disk or Data Pack";
    panel.allowedContentTypes = typesForExtensions(@[ @"dsk", @"ddp" ]);
    if ([panel runModal] != NSModalResponseOK || !panel.URL)
        return;
    char dest[1024];
    if (adamsession_import_media(_session, panel.URL.path.UTF8String, dest,
                                 sizeof(dest)) != 0)
        NSLog(@"import: %s", adamsession_last_error(_session));
}

- (void)loadCartridge:(id)sender
{
    (void)sender;
    NSOpenPanel *panel = [NSOpenPanel openPanel];
    panel.title = @"Load Cartridge";
    panel.allowedContentTypes =
        typesForExtensions(@[ @"rom", @"col", @"bin" ]);
    if ([panel runModal] != NSModalResponseOK || !panel.URL)
        return;
    char dest[1024];
    if (adamsession_import_media(_session, panel.URL.path.UTF8String, dest,
                                 sizeof(dest)) != 0) {
        NSLog(@"cartridge: %s", adamsession_last_error(_session));
        return;
    }
    adamsession_set_str(_session, "cart_path", dest);
    adamsession_set_int(_session, "machine", 1);
    [self restartSession];
}

- (void)ejectCartridge:(id)sender
{
    (void)sender;
    adamsession_set_str(_session, "cart_path", "");
    adamsession_set_int(_session, "machine", 0);
    [self restartSession];
}

- (void)showFujiNetConfig:(id)sender
{
    (void)sender;
    if (adamsession_fujinet_external(_session)) {
        NSAlert *alert = [[NSAlert alloc] init];
        alert.messageText = @"FujiNet is external";
        alert.informativeText = @"Use the web UI of the FujiNet instance "
                                @"that connects to this app.";
        [alert runModal];
        return;
    }
    if (_configWindow) {
        [_configWindow makeKeyAndOrderFront:nil];
        return;
    }
    NSRect frame = NSMakeRect(0, 0, 1000, 760);
    /* Miniaturizable so Window ▸ Minimize (and the yellow button) apply to
     * the auxiliary windows too, not just the machine window. */
    _configWindow = [[NSWindow alloc]
        initWithContentRect:frame
                  styleMask:NSWindowStyleMaskTitled |
                            NSWindowStyleMaskClosable |
                            NSWindowStyleMaskMiniaturizable |
                            NSWindowStyleMaskResizable
                    backing:NSBackingStoreBuffered
                      defer:NO];
    _configWindow.title = @"FujiNet Configuration";
    _configWindow.releasedWhenClosed = NO;
    WKWebView *web = [[WKWebView alloc] initWithFrame:frame];
    web.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    web.UIDelegate = self;
    NSString *url = [NSString
        stringWithUTF8String:adamsession_fujinet_webui_url(_session)];
    [web loadRequest:[NSURLRequest
                         requestWithURL:[NSURL URLWithString:url]]];
    _configWindow.contentView = web;
    [_configWindow center];
    [_configWindow makeKeyAndOrderFront:nil];
}

/* The FujiNet web UI's OneDrive/Google Drive "Authorize" buttons open the
 * provider's consent page via window.open(). WKWebView has no popup window
 * of its own to show it in unless a UIDelegate supplies one, so hand the URL
 * to the system browser instead: Google and Microsoft both reject OAuth
 * flows from an embedded webview's user-agent anyway. */
- (WKWebView *)webView:(WKWebView *)webView
    createWebViewWithConfiguration:(WKWebViewConfiguration *)configuration
               forNavigationAction:(WKNavigationAction *)navigationAction
                    windowFeatures:(WKWindowFeatures *)windowFeatures
{
    (void)webView;
    (void)configuration;
    (void)windowFeatures;
    if (navigationAction.request.URL)
        [[NSWorkspace sharedWorkspace] openURL:navigationAction.request.URL];
    return nil;
}

- (void)showFujiNetLog:(id)sender
{
    (void)sender;
    if (adamsession_fujinet_external(_session)) {
        NSAlert *alert = [[NSAlert alloc] init];
        alert.messageText = @"FujiNet is external";
        alert.informativeText = @"Its console output is in the process "
                                @"that is running it.";
        [alert runModal];
        return;
    }
    if (_logWindow) {
        [_logWindow makeKeyAndOrderFront:nil];
        return;
    }
    NSRect frame = NSMakeRect(0, 0, 820, 560);
    _logWindow = [[NSWindow alloc]
        initWithContentRect:frame
                  styleMask:NSWindowStyleMaskTitled |
                            NSWindowStyleMaskClosable |
                            NSWindowStyleMaskMiniaturizable |
                            NSWindowStyleMaskResizable
                    backing:NSBackingStoreBuffered
                      defer:NO];
    _logWindow.title = @"FujiNet Console Log";
    _logWindow.releasedWhenClosed = NO;

    NSScrollView *scroll =
        [[NSScrollView alloc] initWithFrame:NSMakeRect(0, 36, 820, 524)];
    scroll.hasVerticalScroller = YES;
    scroll.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    _logView = [[NSTextView alloc] initWithFrame:frame];
    _logView.editable = NO;
    _logView.font = [NSFont monospacedSystemFontOfSize:11
                                                weight:NSFontWeightRegular];
    scroll.documentView = _logView;
    {
        /* the log over a strip with the Help button */
        NSView *box = [[NSView alloc] initWithFrame:frame];
        NSButton *help = AdamHelpButton(@"fujilog");
        [help setFrameOrigin:NSMakePoint(10, 6)];
        help.autoresizingMask = NSViewMaxXMargin | NSViewMaxYMargin;
        [box addSubview:scroll];
        [box addSubview:help];
        _logWindow.contentView = box;
    }
    AdamSetHelpContext(_logWindow, @"fujilog");

    _logTimer = [NSTimer
        scheduledTimerWithTimeInterval:1.0
                               repeats:YES
                                 block:^(NSTimer *timer) {
                                   (void)timer;
                                   [self refreshLog];
                                 }];
    [self refreshLog];
    [_logWindow center];
    [_logWindow makeKeyAndOrderFront:nil];
}

- (void)refreshLog
{
    static char buf[128 * 1024];
    int n = adamsession_fujinet_copy_log(_session, buf, sizeof(buf));
    NSString *text = n > 0 ? [NSString stringWithUTF8String:buf]
                           : @"(no FujiNet output yet)";
    if (text)
        _logView.string = text;
    [_logView scrollToEndOfDocument:nil];
}

/* F12 and View ▸ Debugger: shows the window (which stops the machine) or
 * closes it (which lets it run). */
- (void)toggleDebugger:(id)sender
{
    (void)sender;
    [DebuggerWindow toggleForSession:_session];
}

- (void)toggleControllers:(id)sender
{
    (void)sender;
    [_controllers toggle];
}

/* ---- toast, console actions, the app's keys ---------------------------------- */

- (void)showToast:(NSString *)text
{
    if (!text) return;
    _toast.stringValue = text;
    _toast.alphaValue = 1.0;
    const NSUInteger serial = ++_toastSerial;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(TOAST_SECONDS * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        /* a newer message restarts the clock */
        if (serial != self->_toastSerial) return;
        [NSAnimationContext runAnimationGroup:^(NSAnimationContext *ctx) {
            ctx.duration = 0.5;
            self->_toast.animator.alphaValue = 0.0;
        } completionHandler:nil];
    });
}

/* A console action (ADAM_SYSACT_*) run on the UI thread, from the strip or a
 * gamepad button (a bound key runs its action inside the session). */
- (void)runSysaction:(int)sysact
{
    switch (sysact) {
    case ADAM_SYSACT_RESET_COMPUTER:
        adamsession_sysaction(_session, sysact);
        [self showToast:@"Computer reset"];
        break;
    case ADAM_SYSACT_RESET_GAME:
        adamsession_sysaction(_session, sysact);
        [self showToast:@"Game reset"];
        break;
    default:
        break;
    }
}

/* What the 50 ms timer does: the console actions a gamepad button posted (the
 * pad thread cannot touch AppKit), and a toast when a gamepad came or went. */
- (void)sysactTick
{
    int sysact;
    while (adamsession_sysaction_take(_session, &sysact)) [self runSysaction:sysact];
    const unsigned gen = adamsession_gamepad_generation(_session);
    if (gen != _toastGeneration) {
        _toastGeneration = gen;
        char msg[160];
        if (adamsession_gamepad_last_event(_session, msg, (int)sizeof msg) > 0)
            [self showToast:@(msg)];
    }
}

/* F9 and F12 are the app's and not bindable; called with a key typed in the
 * Controllers panel. YES when taken. */
- (BOOL)handleAppKey:(uint32_t)keysym
{
    if (keysym == ADAMSESSION_KEYSYM_F9) {
        [_controllers toggle];
        return YES;
    }
    if (keysym == ADAMSESSION_KEYSYM_F12) {
        [DebuggerWindow toggleForSession:_session];
        return YES;
    }
    return NO;
}

/* ---- settings (SettingsWindow.m) --------------------------------------------- */

- (void)showSettings:(id)sender
{
    (void)sender;
    if (!_settings) {
        __weak AppDelegate *weakSelf = self;
        _settings = [[AdamSettingsWindow alloc] initWithSession:_session];
        _settings.onDisplay = ^{ [weakSelf applyDisplaySettings]; };
        _settings.onControls = ^(BOOL open) { [weakSelf controls:open]; };
        _settings.onInput = ^{ [weakSelf refreshControllers]; };
        _settings.onWebUI = ^{ [weakSelf showFujiNetConfig:nil]; };
        _settings.onRestart = ^{ [weakSelf restartSession]; };
    }
    [_settings show];
}

/* The Settings window's Open Controllers and Reset Controls. */
- (void)controls:(BOOL)open
{
    if (open) {
        [_controllers show];
        return;
    }
    [_controllers refresh];
    [self showToast:@"Default controls restored"];
}

- (void)refreshControllers { [_controllers refresh]; }

- (void)windowWillClose:(NSNotification *)note
{
    if (note.object == _window) [self saveWindowSize];
}

/* Losing key status with keys held would leave the machine believing they
 * are still down. */
- (void)windowDidResignKey:(NSNotification *)note
{
    if (note.object == _window)
        ADAMKeyFocusLost(_session);
}

/* ---- menus ---------------------------------------------------------------- */

- (NSMenuItem *)item:(NSString *)title action:(SEL)sel key:(NSString *)key
{
    NSMenuItem *item = [[NSMenuItem alloc] initWithTitle:title
                                                  action:sel
                                           keyEquivalent:key];
    item.target = self;
    return item;
}

- (void)buildMenus
{
    NSString *appName = @"FujiNet Go Adam";
    NSMenu *menubar = [[NSMenu alloc] init];

    /* A menu bar built in code gets nothing for free: the standard items
     * every Mac app is expected to have (Services, Hide/Hide Others/Show
     * All, Minimize/Zoom, the window list) exist only if they are added
     * here -- and Services and the window list stay empty until AppKit is
     * told which menus they belong to (servicesMenu / windowsMenu). */
    NSMenuItem *appItem = [[NSMenuItem alloc] init];
    NSMenu *appMenu = [[NSMenu alloc] init];
    [appMenu addItemWithTitle:[@"About " stringByAppendingString:appName]
                       action:@selector(orderFrontStandardAboutPanel:)
                keyEquivalent:@""];
    [appMenu addItem:[NSMenuItem separatorItem]];

    [appMenu addItem:[self item:@"Settings…"
                         action:@selector(showSettings:)
                            key:@","]];
    [appMenu addItem:[NSMenuItem separatorItem]];

    NSMenu *servicesMenu = [[NSMenu alloc] initWithTitle:@"Services"];
    NSMenuItem *servicesItem = [appMenu addItemWithTitle:@"Services"
                                                  action:NULL
                                           keyEquivalent:@""];
    servicesItem.submenu = servicesMenu;
    NSApp.servicesMenu = servicesMenu;
    [appMenu addItem:[NSMenuItem separatorItem]];

    [appMenu addItemWithTitle:[@"Hide " stringByAppendingString:appName]
                       action:@selector(hide:)
                keyEquivalent:@"h"];
    NSMenuItem *hideOthers =
        [appMenu addItemWithTitle:@"Hide Others"
                           action:@selector(hideOtherApplications:)
                    keyEquivalent:@"h"];
    hideOthers.keyEquivalentModifierMask =
        NSEventModifierFlagOption | NSEventModifierFlagCommand;
    [appMenu addItemWithTitle:@"Show All"
                       action:@selector(unhideAllApplications:)
                keyEquivalent:@""];
    [appMenu addItem:[NSMenuItem separatorItem]];

    [appMenu addItemWithTitle:[@"Quit " stringByAppendingString:appName]
                       action:@selector(terminate:)
                keyEquivalent:@"q"];
    appItem.submenu = appMenu;
    [menubar addItem:appItem];

    NSMenuItem *machineItem = [[NSMenuItem alloc] init];
    NSMenu *machine = [[NSMenu alloc] initWithTitle:@"Machine"];
    [machine addItem:[self item:@"Reset Computer (ADAM)"
                         action:@selector(resetAdam:)
                            key:@""]];
    [machine addItem:[self item:@"Reset Game (ColecoVision)"
                         action:@selector(resetGame:)
                            key:@""]];
    machineItem.submenu = machine;
    [menubar addItem:machineItem];

    NSMenuItem *mediaItem = [[NSMenuItem alloc] init];
    NSMenu *media = [[NSMenu alloc] initWithTitle:@"Media"];
    [media addItem:[self item:@"Import Disk or Data Pack…"
                       action:@selector(importMedia:)
                          key:@"i"]];
    [media addItem:[self item:@"Load Cartridge…"
                       action:@selector(loadCartridge:)
                          key:@""]];
    [media addItem:[self item:@"Eject Cartridge"
                       action:@selector(ejectCartridge:)
                          key:@""]];
    mediaItem.submenu = media;
    [menubar addItem:mediaItem];

    NSMenuItem *fujiItem = [[NSMenuItem alloc] init];
    NSMenu *fuji = [[NSMenu alloc] initWithTitle:@"FujiNet"];
    [fuji addItem:[self item:@"Configuration…"
                      action:@selector(showFujiNetConfig:)
                         key:@""]];
    [fuji addItem:[self item:@"Console Log…"
                      action:@selector(showFujiNetLog:)
                         key:@""]];
    fujiItem.submenu = fuji;
    [menubar addItem:fujiItem];

    NSMenuItem *viewItem = [[NSMenuItem alloc] init];
    NSMenu *view = [[NSMenu alloc] initWithTitle:@"View"];
    NSMenuItem *fs = [view addItemWithTitle:@"Toggle Full Screen"
                                     action:@selector(toggleFullScreen:)
                              keyEquivalent:@"f"];
    fs.keyEquivalentModifierMask =
        NSEventModifierFlagControl | NSEventModifierFlagCommand;
    [view addItem:[self item:@"Controllers"
                      action:@selector(toggleControllers:)
                         key:@"k"]];
    NSMenuItem *dbg = [self item:@"Debugger"
                          action:@selector(toggleDebugger:)
                             key:[NSString stringWithFormat:@"%C",
                                           (unichar)NSF12FunctionKey]];
    dbg.keyEquivalentModifierMask = 0;
    [view addItem:dbg];
    viewItem.submenu = view;
    [menubar addItem:viewItem];

    /* Window menu. AppKit appends the list of open windows (the main
     * window, the debugger, the FujiNet console log) to whichever menu is
     * handed to windowsMenu, and manages their check marks -- that list is
     * what "show or hide windows" means to a Mac user. */
    NSMenuItem *windowItem = [[NSMenuItem alloc] init];
    NSMenu *windowMenu = [[NSMenu alloc] initWithTitle:@"Window"];
    /* Close lives here rather than in a File menu: there is no File menu,
     * and the debugger / config / log windows need a keyboard close. */
    [windowMenu addItemWithTitle:@"Close"
                          action:@selector(performClose:)
                   keyEquivalent:@"w"];
    [windowMenu addItemWithTitle:@"Minimize"
                          action:@selector(performMiniaturize:)
                   keyEquivalent:@"m"];
    [windowMenu addItemWithTitle:@"Zoom"
                          action:@selector(performZoom:)
                   keyEquivalent:@""];
    [windowMenu addItem:[NSMenuItem separatorItem]];
    [windowMenu addItemWithTitle:@"Bring All to Front"
                          action:@selector(arrangeInFront:)
                   keyEquivalent:@""];
    windowItem.submenu = windowMenu;
    [menubar addItem:windowItem];
    NSApp.windowsMenu = windowMenu;

    NSMenuItem *helpItem = [[NSMenuItem alloc] init];
    NSMenu *help = [[NSMenu alloc] initWithTitle:@"Help"];
    /* openHelp:, not showHelp: (AppKit's: "Help isn't available") */
    [help addItem:[self item:@"FujiNet Go Adam Help" action:@selector(openHelp:) key:@"?"]];
    helpItem.submenu = help;
    [menubar addItem:helpItem];

    NSApp.mainMenu = menubar;
    NSApp.helpMenu = help;
    /* the Help menu's search field finds the Help's sections too */
    [NSApp registerUserInterfaceItemSearchHandler:[AdamHelpWindow shared]];
}

/* For the window in front: Settings, the debugger's tab ... */
- (void)openHelp:(id)sender
{
    (void)sender;
    [[AdamHelpWindow shared] showFor:[NSApp keyWindow]];
}

/* ---- lifecycle ------------------------------------------------------------ */

- (void)applicationDidFinishLaunching:(NSNotification *)note
{
    (void)note;

    /* An emulator is latency-critical work: App Nap must not throttle the
     * machine thread or coalesce its timers when the window is behind
     * another, and Game Mode (Info.plist) asks the system to favour it. */
    _activity = [[NSProcessInfo processInfo]
        beginActivityWithOptions:(NSActivityUserInitiated | NSActivityLatencyCritical)
                          reason:@"Emulating an ADAM"];
    [self buildMenus];

    NSRect frame = NSMakeRect(0, 0, 1088, 902);
    {
        const int w = adamsession_get_int(_session, "window_width", 1088);
        const int h = adamsession_get_int(_session, "window_height", 902);
        if (w >= 200 && h >= 200)
            frame = NSMakeRect(0, 0, w, h);
    }
    _window = [[NSWindow alloc]
        initWithContentRect:frame
                  styleMask:NSWindowStyleMaskTitled |
                            NSWindowStyleMaskClosable |
                            NSWindowStyleMaskMiniaturizable |
                            NSWindowStyleMaskResizable
                    backing:NSBackingStoreBuffered
                      defer:NO];
    _window.title = @"FujiNet Go Adam";
    _window.delegate = self;
    _window.contentMinSize =
        NSMakeSize(ADAMSESSION_FB_WIDTH, ADAMSESSION_FB_HEIGHT);

    /* layer-backed, so the display's layer and the toast over it composite in
     * the order they were added */
    [(NSView *)_window.contentView setWantsLayer:YES];
    _display = [[DisplayView alloc] initWithSession:_session];
    _display.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    _display.frame = ((NSView *)_window.contentView).bounds;
    [_window.contentView addSubview:_display];
    [self applyDisplaySettings];

    /* The toast: a label over the top of the picture that fades. */
    {
        NSView *content = _window.contentView;
        _toast = [NSTextField labelWithString:@""];
        _toast.font = [NSFont boldSystemFontOfSize:13];
        _toast.textColor = NSColor.whiteColor;
        _toast.drawsBackground = YES;
        _toast.backgroundColor = [NSColor colorWithWhite:0.0 alpha:0.7];
        _toast.alignment = NSTextAlignmentCenter;
        _toast.alphaValue = 0.0;
        [_toast setFrame:NSMakeRect(0, content.bounds.size.height - 34, content.bounds.size.width, 26)];
        [_toast setAutoresizingMask:NSViewWidthSizable | NSViewMinYMargin];
        [content addSubview:_toast];
    }

    __weak AppDelegate *weakDelegate = self;
    _controllers = [[ADAMControllersWindow alloc] initWithSession:_session
                                                          appKeys:^BOOL(uint32_t keysym) {
        return [weakDelegate handleAppKey:keysym];
    }];
    _controllers.sysactionHandler = ^(int sysact) { [weakDelegate runSysaction:sysact]; };
    /* No toast for the pads already attached at launch. */
    _toastGeneration = adamsession_gamepad_generation(_session);

    [_window center];
    [_window makeKeyAndOrderFront:nil];
    [_window makeFirstResponder:_display];
    [_display start];

    /* Developer affordance shared with the other frontends. */
    if (getenv("ADAM_OPEN_DEBUGGER"))
        [DebuggerWindow showForSession:_session];
    /* (the old keypad name still works) */
    if (getenv("ADAM_OPEN_CONTROLLERS") || getenv("ADAM_OPEN_KEYPAD"))
        [_controllers toggle];

    /* Console actions a gamepad posted and pads coming and going: well inside
     * 50 ms. */
    _sysactTimer = [NSTimer scheduledTimerWithTimeInterval:0.05
        repeats:YES block:^(NSTimer *tmr) { (void)tmr; [weakDelegate sysactTick]; }];
    _sysactTimer.tolerance = 0.01;

    /* F9 in the machine window opens the Controllers panel (the panel handles
     * its own F9; the debugger keeps F9 for breakpoints). */
    _keyMonitor = [NSEvent addLocalMonitorForEventsMatchingMask:NSEventMaskKeyDown
        handler:^NSEvent *(NSEvent *evt) {
            AppDelegate *strong = weakDelegate;
            if (strong && evt.window == strong->_window && !evt.isARepeat &&
                !(evt.modifierFlags & (NSEventModifierFlagCommand | NSEventModifierFlagControl |
                                       NSEventModifierFlagOption | NSEventModifierFlagShift)) &&
                adamsession_keysym_from_macos_keycode(evt.keyCode) == ADAMSESSION_KEYSYM_F9) {
                [strong->_controllers toggle];
                return nil;
            }
            return evt;
        }];
}

/* The window's content size for the next start (not while fullscreen). */
- (void)saveWindowSize
{
    if (!_window || (_window.styleMask & NSWindowStyleMaskFullScreen))
        return;
    NSSize size = ((NSView *)_window.contentView).bounds.size;
    if (size.width < 200 || size.height < 200)
        return;
    adamsession_set_int(_session, "window_width", (int)size.width);
    adamsession_set_int(_session, "window_height", (int)size.height);
    adamsession_settings_flush(_session);
}

- (void)applicationWillTerminate:(NSNotification *)note
{
    (void)note;
    _terminating = YES;
    [self saveWindowSize];
    [_logTimer invalidate];
    [_sysactTimer invalidate];
    if (_keyMonitor) {
        [NSEvent removeMonitor:_keyMonitor];
        _keyMonitor = nil;
    }
    [_display stop];
    if (_activity) {
        [[NSProcessInfo processInfo] endActivity:_activity];
        _activity = nil;
    }
    adamsession_stop(_session);
}

- (BOOL)applicationShouldTerminateAfterLastWindowClosed:
    (NSApplication *)sender
{
    (void)sender;
    return YES;
}

@end
