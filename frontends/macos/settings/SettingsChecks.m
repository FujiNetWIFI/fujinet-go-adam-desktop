/*
 * See SettingsChecks.h.
 *
 * Copyright (C) 2026 Thomas Cherryhomes
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

#import "SettingsChecks.h"

#import "SettingsForm.h"

#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

static int g_failures, g_checks;

void check(BOOL good, NSString *what)
{
    g_checks++;
    if (good) return;
    g_failures++;
    fprintf(stderr, "FAIL %s\n", what.UTF8String);
}

/* What a person sees or clicks, not the views inside it. */
static void collect(NSView *view, NSMutableArray<NSView *> *out)
{
    if (view.hiddenOrHasHiddenAncestor) return;
    if ([view isKindOfClass:[NSControl class]]) {
        [out addObject:view];
        return;
    }
    for (NSView *sub in view.subviews) collect(sub, out);
}

static void checkAmbiguous(NSView *view, NSString *where)
{
    if (view.hiddenOrHasHiddenAncestor) return;
    check(!view.hasAmbiguousLayout,
          [NSString stringWithFormat:@"%@: ambiguous layout: %@", where, view]);
    if ([view isKindOfClass:[NSControl class]]) return;
    for (NSView *sub in view.subviews) checkAmbiguous(sub, where);
}

static NSString *nameOf(NSView *view)
{
    if ([view isKindOfClass:[NSPopUpButton class]])
        return [NSString stringWithFormat:@"pop-up \"%@\"", ((NSPopUpButton *)view).titleOfSelectedItem];
    if ([view isKindOfClass:[NSButton class]])
        return [NSString stringWithFormat:@"button \"%@\"", ((NSButton *)view).title];
    return [NSString stringWithFormat:@"text \"%@\"", ((NSControl *)view).stringValue];
}

static NSRect placeOf(NSView *view, NSView *pane)
{
    return [pane convertRect:[view alignmentRectForFrame:view.frame] fromView:view.superview];
}

/* inside is what the pane has to fill. */
static void checkLayout(NSView *pane, NSSize inside, NSString *where)
{
    checkAmbiguous(pane, where);
    check(fabs(NSWidth(pane.frame) - inside.width) < 1.0 &&
          fabs(NSHeight(pane.frame) - inside.height) < 1.0,
          [NSString stringWithFormat:@"%@: the pane is %@, the window's inside %@", where,
              NSStringFromSize(pane.frame.size), NSStringFromSize(inside)]);

    NSMutableArray<NSView *> *views = [NSMutableArray array];
    collect(pane, views);
    check(views.count > 2, [where stringByAppendingString:@": the pane is empty"]);
    CGFloat edge = -1.0, width = -1.0;
    for (NSUInteger i = 0; i < views.count; i++) {
        NSView *view = views[i];
        const NSRect place = placeOf(view, pane);
        NSString *name = [NSString stringWithFormat:@"%@: %@ %@", where, nameOf(view),
                             NSStringFromRect(place)];
        check(NSContainsRect(NSInsetRect(pane.bounds, 8.0, 8.0), place),
              [name stringByAppendingString:@" is outside the pane or against its edge"]);

        /* room for its text */
        NSTextField *text = [view isKindOfClass:[NSTextField class]] ? (NSTextField *)view : nil;
        if (text && !text.editable) {
            const NSSize need = [text.cell cellSizeForBounds:NSMakeRect(0, 0, NSWidth(place) + 0.5, 10000)];
            check(need.width <= NSWidth(place) + 1.0 && need.height <= NSHeight(place) + 1.0,
                  [NSString stringWithFormat:@"%@ needs %@", name, NSStringFromSize(need)]);
            /* one that shortens its text says it fits */
            const NSLineBreakMode breaks = text.lineBreakMode;
            check((breaks != NSLineBreakByTruncatingTail && breaks != NSLineBreakByTruncatingMiddle) ||
                  text.attributedStringValue.size.width <= NSWidth(place) + 1.0,
                  [name stringByAppendingString:@" is shortened"]);
        } else if (!text) {
            NSSize need = view.intrinsicContentSize;
            if ([view isKindOfClass:[NSPopUpButton class]]) {
                /* that is for its longest item, which only the menu has to show */
                NSString *title = ((NSPopUpButton *)view).titleOfSelectedItem ?: @"";
                need.width = [title sizeWithAttributes:
                    @{ NSFontAttributeName: ((NSControl *)view).font }].width + 36.0;
            }
            check(need.width <= NSWidth(place) + 1.0 && need.height <= NSHeight(place) + 1.0,
                  [NSString stringWithFormat:@"%@ needs %@", name, NSStringFromSize(need)]);
        }

        if ([view isKindOfClass:[NSPopUpButton class]] || [view isKindOfClass:[NSSlider class]] ||
            (text && text.editable)) {
            if (edge < 0) edge = NSMinX(place);
            if (width < 0 && ![view.identifier isEqual:FujiSettingsNumberField]) width = NSWidth(place);
            const BOOL number = [view.identifier isEqual:FujiSettingsNumberField];
            check(fabs(NSMinX(place) - edge) < 1.0 && (number || fabs(NSWidth(place) - width) < 1.0),
                  [name stringByAppendingString:@" is off the common edge or width"]);
        }
        for (NSUInteger j = i + 1; j < views.count; j++) {
            const NSRect both = NSIntersectionRect(place, placeOf(views[j], pane));
            check(NSWidth(both) < 1.0 || NSHeight(both) < 1.0,
                  [NSString stringWithFormat:@"%@ overlaps %@", name, nameOf(views[j])]);
        }
    }
}

/* host is the window or, without one, the view. */
static void savePicture(NSView *view, id<NSAppearanceCustomization> host, NSString *path, BOOL dark)
{
    NSAppearance *look = [NSAppearance appearanceNamed:dark ? NSAppearanceNameDarkAqua
                                                            : NSAppearanceNameAqua];
    host.appearance = look;
    [view layoutSubtreeIfNeeded];
    [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.1]];
    const NSRect all = view.bounds;
    NSBitmapImageRep *rep = [[NSBitmapImageRep alloc]
        initWithBitmapDataPlanes:NULL
                      pixelsWide:(NSInteger)(NSWidth(all) * 2)
                      pixelsHigh:(NSInteger)(NSHeight(all) * 2)
                   bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO
                  colorSpaceName:NSCalibratedRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
    rep.size = all.size;
    /* the window's own background first: the toolbar's highlight blends with it */
    [NSGraphicsContext saveGraphicsState];
    NSGraphicsContext.currentContext = [NSGraphicsContext graphicsContextWithBitmapImageRep:rep];
    [look performAsCurrentDrawingAppearance:^{
        [NSColor.windowBackgroundColor set];
        NSRectFill(NSMakeRect(0, 0, NSWidth(all), NSHeight(all)));
    }];
    [NSGraphicsContext restoreGraphicsState];
    [view cacheDisplayInRect:all toBitmapImageRep:rep];
    NSData *png = [rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
    check(png && [png writeToFile:path atomically:YES],
          [@"could not write " stringByAppendingString:path]);
}

/* The first pop-up offering title, chosen as a click would. */
BOOL choose(NSView *pane, NSString *title)
{
    NSMutableArray<NSView *> *views = [NSMutableArray array];
    collect(pane, views);
    for (NSView *view in views) {
        if (![view isKindOfClass:[NSPopUpButton class]]) continue;
        NSPopUpButton *popup = (NSPopUpButton *)view;
        if (!popup.enabled || [popup indexOfItemWithTitle:title] < 0) continue;
        [popup selectItemWithTitle:title];
        return [popup sendAction:popup.action to:popup.target];
    }
    return NO;
}

BOOL enterText(NSView *pane, NSString *text)
{
    NSMutableArray<NSView *> *views = [NSMutableArray array];
    collect(pane, views);
    for (NSView *view in views) {
        if (![view isKindOfClass:[NSTextField class]]) continue;
        NSTextField *field = (NSTextField *)view;
        if (!field.editable || !field.enabled) continue;
        field.stringValue = text;
        return [field sendAction:field.action to:field.target];
    }
    return NO;
}

BOOL shows(NSView *pane, NSString *label)
{
    NSMutableArray<NSView *> *views = [NSMutableArray array];
    collect(pane, views);
    for (NSView *view in views)
        if ([view isKindOfClass:[NSTextField class]] &&
            [((NSTextField *)view).stringValue isEqual:label]) return YES;
    return NO;
}

static void savePictures(NSView *view, id<NSAppearanceCustomization> host, NSString *folder,
                         NSString *where)
{
    for (int dark = 0; dark < 2; dark++)
        savePicture(view, host, [folder stringByAppendingPathComponent:
            [NSString stringWithFormat:@"%@-%@.png", [where stringByReplacingOccurrencesOfString:@"/"
                withString:@"-"], dark ? @"dark" : @"light"]], dark);
    host.appearance = nil;
}

BOOL toggle(NSView *pane, NSString *title)
{
    NSMutableArray<NSView *> *views = [NSMutableArray array];
    collect(pane, views);
    for (NSView *view in views) {
        if (![view isKindOfClass:[NSButton class]] || [view isKindOfClass:[NSPopUpButton class]]) continue;
        NSButton *button = (NSButton *)view;
        if (![button.title isEqual:title]) continue;
        if (!button.enabled) return NO;
        button.state = button.state == NSControlStateValueOn ? NSControlStateValueOff
                                                             : NSControlStateValueOn;
        return [button sendAction:button.action to:button.target];
    }
    return NO;
}

/* The pane fills the window, but for the buttons under it. */
static void checkWindow(FujiSettingsShell *settings, NSString *where)
{
    [settings.window layoutIfNeeded];
    NSSize inside = settings.window.contentView.bounds.size;
    if (settings.footer) {
        inside.height -= NSHeight(settings.footer.frame);
        checkAmbiguous(settings.footer, where);
    }
    checkLayout(settings.pane, inside, where);
}

static void checkInWindow(FujiSettingsShell *settings, NSString *folder, NSString *variant)
{
    NSString *first = [settings.class paneNames].firstObject;
    settings.tallest = 10000;            /* whatever screen this has */
    [settings showPane:first];
    check(settings.window.visible, @"the window is on the screen");
    if (NSIsEmptyRect(settings.window.screen.frame)) {
        /* the CI machine: AppKit moves the window below a menu bar that is not
         * there, but only the second time it comes to the front */
        [settings showPane:first];
    }
    const NSRect opened = settings.window.frame;
    [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.2]];
    check(NSEqualRects(opened, settings.window.frame),
          [NSString stringWithFormat:@"the window moved once it was open: %@, then %@",
              NSStringFromRect(opened), NSStringFromRect(settings.window.frame)]);
    const CGFloat top = NSMaxY(settings.window.frame);
    for (NSString *pane in [settings.class paneNames]) {
        NSString *where = [NSString stringWithFormat:@"%@-%@", pane.lowercaseString, variant];
        [settings showPane:pane];
        check(fabs(NSMaxY(settings.window.frame) - top) < 1.0,
              [NSString stringWithFormat:@"%@: the top edge moved from %.1f: %@", where, top,
                  NSStringFromRect(settings.window.frame)]);
        checkWindow(settings, where);
        if (folder)                      /* with the toolbar */
            savePictures(settings.window.contentView.superview, settings.window, folder, where);
    }
    [settings showPane:first];

    /* a screen too low for the pane */
    const CGFloat low = floor(NSHeight(settings.window.contentView.frame) / 2.0);
    settings.tallest = low;
    [settings fitWindow];
    check(settings.pane.enclosingScrollView != nil &&
          fabs(NSHeight(settings.window.contentView.frame) - low) < 1.0 &&
          fabs(NSMaxY(settings.window.frame) - top) < 1.0, @"a pane that does not fit scrolls");
    settings.tallest = 10000;
    [settings fitWindow];
    checkWindow(settings, @"after scrolling");
    settings.tallest = 0;
}

static void checkAlone(FujiSettingsShell *settings, NSString *folder, NSString *variant)
{
    for (NSString *name in [settings.class paneNames]) {
        NSString *where = [NSString stringWithFormat:@"%@-%@", name.lowercaseString, variant];
        NSView *pane = [settings paneWithoutWindow:name];
        const NSSize size = pane.fittingSize;
        NSView *host = [[NSView alloc] initWithFrame:NSMakeRect(0, 0, size.width, size.height)];
        [host addSubview:pane];
        [NSLayoutConstraint activateConstraints:@[
            [pane.topAnchor constraintEqualToAnchor:host.topAnchor],
            [pane.leadingAnchor constraintEqualToAnchor:host.leadingAnchor],
        ]];
        [host layoutSubtreeIfNeeded];
        checkLayout(pane, host.bounds.size, where);
        if (folder) savePictures(host, host, folder, where);
        [pane removeFromSuperview];
    }
}

void checkPanes(FujiSettingsShell *settings, BOOL window, NSString *folder, NSString *variant)
{
    if (window) checkInWindow(settings, folder, variant);
    else checkAlone(settings, folder, variant);
}

static int runTest(SettingsTest test, BOOL window, NSString *folder)
{
    alarm(90);                       /* a window server that never answers */
    setvbuf(stdout, NULL, _IOLBF, 0);    /* what failed is out before a crash */
    if (folder)
        [NSFileManager.defaultManager createDirectoryAtPath:folder withIntermediateDirectories:YES
                                                 attributes:nil error:NULL];
    [NSApplication sharedApplication];
    if (window) NSApp.activationPolicy = NSApplicationActivationPolicyAccessory;

    NSString *base = [NSTemporaryDirectory() stringByAppendingPathComponent:
        [@"settings-test-" stringByAppendingString:NSUUID.UUID.UUIDString]];
    NSString *config = [base stringByAppendingPathComponent:@"config"];
    NSString *data = [base stringByAppendingPathComponent:@"data"];
    for (NSString *each in @[ config, data ])
        if (![NSFileManager.defaultManager createDirectoryAtPath:each withIntermediateDirectories:YES
                                                      attributes:nil error:NULL]) return 1;
    test(window, config, data, folder);
    [NSFileManager.defaultManager removeItemAtPath:base error:NULL];
    printf("%s: %d checks, %d failures\n", window ? "in a window" : "panes only, no window",
           g_checks, g_failures);
    fflush(stdout);
    return g_failures ? 1 : 0;
}

/* AppKit may end the process when it has no window server: run in another.
 * The exit code, or -1 if a signal ended it. */
static int runChild(const char *self, const char *how, NSString *folder)
{
    NSTask *task = [[NSTask alloc] init];
    task.executableURL = [NSURL fileURLWithPath:@(self)];
    task.arguments = folder ? @[ @(how), folder ] : @[ @(how) ];
    if (![task launchAndReturnError:NULL]) return -1;
    [task waitUntilExit];
    if (task.terminationReason == NSTaskTerminationReasonExit) return task.terminationStatus;
    fprintf(stderr, "%s ended with signal %d\n", how, task.terminationStatus);
    return -1;
}

/* Whether AppKit works here at all, with none of the app's code: if it does, a
 * test that dies is the app's fault and not the machine's. */
static int probe(BOOL window)
{
    alarm(60);
    [NSApplication sharedApplication];
    NSButton *button = [NSButton checkboxWithTitle:@"Probe" target:nil action:NULL];
    [button layoutSubtreeIfNeeded];
    if (window) {
        NSApp.activationPolicy = NSApplicationActivationPolicyAccessory;
        NSWindow *shown = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 200, 100)
                                                      styleMask:NSWindowStyleMaskTitled
                                                        backing:NSBackingStoreBuffered
                                                          defer:NO];
        shown.releasedWhenClosed = NO;
        [shown.contentView addSubview:button];
        [shown makeKeyAndOrderFront:nil];
        [shown displayIfNeeded];
        [shown close];
    }
    return 0;
}

int settingsTestMain(int argc, const char *argv[], SettingsTest test)
{
    @autoreleasepool {
        const BOOL window = argc > 1 && strcmp(argv[1], "--window") == 0;
        if (window || (argc > 1 && strcmp(argv[1], "--views") == 0))
            return runTest(test, window, argc > 2 ? @(argv[2]) : nil);
        if (argc > 1 && strcmp(argv[1], "--probe-window") == 0) return probe(YES);
        if (argc > 1 && strcmp(argv[1], "--probe-views") == 0) return probe(NO);

        NSString *folder = argc > 1 ? @(argv[1]) : nil;
        NSDictionary *login = CFBridgingRelease(CGSessionCopyCurrentDictionary());
        const int whole = runChild(argv[0], "--window", folder);
        if (whole != -1) return whole;
        if (login || runChild(argv[0], "--probe-window", nil) == 0) {
            fprintf(stderr, "FAIL the test died, and a bare window opens here\n");
            return 1;
        }
        fprintf(stderr, "no login session, and no window: the panes by themselves\n");
        const int views = runChild(argv[0], "--views", folder);
        if (views == -1 && runChild(argv[0], "--probe-views", nil) == 0) {
            fprintf(stderr, "FAIL the test died, and AppKit runs here\n");
            return 1;
        }
        if (views == -1) {
            fprintf(stderr, "SKIP: AppKit does not run here\n");
            return 77;
        }
        return views;
    }
}
