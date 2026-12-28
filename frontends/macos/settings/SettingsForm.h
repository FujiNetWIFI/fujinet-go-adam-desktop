/*
 * FujiSettingsForm -- one pane of the Settings window: labels on the right of
 * their column, controls on one left edge, grey notes under what they explain,
 * and the Help button at the bottom right. Auto Layout throughout; every pane
 * is as wide as the others and as tall as its visible rows.
 *
 * The same file in every FujiNet Go desktop: nothing here is about one machine.
 *
 * Copyright (C) 2026 Thomas Cherryhomes
 * SPDX-License-Identifier: GPL-3.0-or-later
 */
#pragma once

#import <Cocoa/Cocoa.h>

@interface FujiSettingsForm : NSView
/* help is the app's round Help button. */
- (instancetype)initWithHelpButton:(NSButton *)help;
/* Each adds a row at the bottom, and returns it so it can be hidden. label is
 * nil for a control that says what it is (a checkbox, a button). */
- (NSGridRow *)addLabel:(NSString *)label control:(NSView *)control;
- (NSGridRow *)addNote:(NSString *)text;
/* Buttons side by side. */
- (NSGridRow *)addButtons:(NSArray<NSButton *> *)buttons;
/* A bold line that starts a group. */
- (NSGridRow *)addHeading:(NSString *)text;
/* A name at the left of the column and what is known of it at the right: the
 * text at the right, to fill in. */
- (NSTextField *)addStatus:(NSString *)name;
/* A file's name, to fill in, and its buttons. */
- (NSTextField *)addFile:(NSString *)label buttons:(NSArray<NSButton *> *)buttons;
/* As addStatus:, across the whole pane, with buttons after it. */
- (NSTextField *)addSlot:(NSString *)name buttons:(NSArray<NSButton *> *)buttons;
/* As addNote:, across the whole pane. */
- (NSGridRow *)addWideNote:(NSString *)text;
/* Headings from here on start at the pane's left edge, as addSlot:'s names do. */
@property (nonatomic) BOOL wide;
/* The next row starts a group: more room above it. */
- (void)beginGroup;
/* Another label for the row an addLabel: returned. */
+ (void)setLabel:(NSGridRow *)row text:(NSString *)text;
/* New text for the row an addNote: returned. */
+ (void)setNote:(NSGridRow *)row text:(NSString *)text;
@end

/* A pop-up with these titles, as wide as every other one. */
NSPopUpButton *FujiSettingsPopUp(NSArray<NSString *> *titles, NSInteger selected,
                                   id target, SEL action);
NSButton *FujiSettingsCheckBox(NSString *title, BOOL checked, id target, SEL action);
NSTextField *FujiSettingsField(NSString *text, NSString *placeholder,
                                 id target, SEL action);
/* A number and the arrows that step it, both with this tag and action. */
NSStackView *FujiSettingsNumber(NSInteger tag, id target, SEL action,
                                NSTextField *__strong *field, NSStepper *__strong *stepper);
/* What the layout checks know a number's field by: it is narrower. */
extern NSString *const FujiSettingsNumberField;
/* 0 to 100. It sends its action while it is dragged. */
NSSlider *FujiSettingsSlider(int value, id target, SEL action);
