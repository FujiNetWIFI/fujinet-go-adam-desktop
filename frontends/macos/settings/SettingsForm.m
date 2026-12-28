/*
 * FujiSettingsForm -- see SettingsForm.h.
 *
 * Copyright (C) 2026 Thomas Cherryhomes
 * SPDX-License-Identifier: GPL-3.0-or-later
 */

#import "SettingsForm.h"

#define MARGIN      20.0
#define LABEL_W     140.0
#define COLUMN_GAP  10.0
#define FIELD_W     360.0       /* the notes' width: the column's */
#define CONTROL_W   300.0       /* pop-ups, text fields and sliders */
#define NUMBER_W    64.0
#define STATUS_W    260.0       /* a ROM's name, with its state after it */
#define NOTE_GAP    5.0         /* above a note */
#define ROW_GAP     10.0        /* above a control */
#define GROUP_GAP   22.0        /* above a group's first control */

@implementation FujiSettingsForm {
    NSGridView *_grid;
    BOOL _group;
}

/* A label too long for its column takes another line. */
static NSTextField *leftLabel(NSString *text)
{
    NSTextField *label = [NSTextField labelWithString:text];
    if (label.fittingSize.width <= LABEL_W) return label;
    label = [NSTextField wrappingLabelWithString:text];
    label.selectable = NO;
    label.alignment = NSTextAlignmentRight;
    label.preferredMaxLayoutWidth = LABEL_W;
    [label.widthAnchor constraintEqualToConstant:LABEL_W].active = YES;
    return label;
}

- (instancetype)initWithHelpButton:(NSButton *)help
{
    self = [super initWithFrame:NSZeroRect];
    if (!self) return nil;
    self.translatesAutoresizingMaskIntoConstraints = NO;

    _grid = [NSGridView gridViewWithNumberOfColumns:2 rows:0];
    _grid.translatesAutoresizingMaskIntoConstraints = NO;
    _grid.rowSpacing = 0;            /* each row brings its own */
    _grid.columnSpacing = COLUMN_GAP;
    _grid.rowAlignment = NSGridRowAlignmentFirstBaseline;
    [_grid columnAtIndex:0].width = LABEL_W;
    [_grid columnAtIndex:0].xPlacement = NSGridCellPlacementTrailing;
    [_grid columnAtIndex:1].width = FIELD_W;
    [_grid columnAtIndex:1].xPlacement = NSGridCellPlacementLeading;
    [self addSubview:_grid];

    help.translatesAutoresizingMaskIntoConstraints = NO;
    [self addSubview:help];

    [NSLayoutConstraint activateConstraints:@[
        [self.widthAnchor constraintEqualToConstant:MARGIN + LABEL_W + COLUMN_GAP + FIELD_W + MARGIN],
        [_grid.topAnchor constraintEqualToAnchor:self.topAnchor constant:MARGIN],
        [_grid.leadingAnchor constraintEqualToAnchor:self.leadingAnchor constant:MARGIN],
        [help.topAnchor constraintEqualToAnchor:_grid.bottomAnchor constant:ROW_GAP],
        [help.trailingAnchor constraintEqualToAnchor:self.trailingAnchor constant:-MARGIN],
        [help.bottomAnchor constraintEqualToAnchor:self.bottomAnchor constant:-MARGIN],
    ]];
    return self;
}

- (NSGridRow *)addRow:(NSArray<NSView *> *)views gap:(CGFloat)gap
{
    NSGridRow *row = [_grid addRowWithViews:views];
    if (_grid.numberOfRows > 1)
        row.topPadding = _group ? GROUP_GAP : gap;
    _group = NO;
    return row;
}

- (NSGridRow *)addLabel:(NSString *)label control:(NSView *)control
{
    NSView *left = label ? leftLabel(label) : [NSGridCell emptyContentView];
    NSGridRow *row = [self addRow:@[ left, control ] gap:ROW_GAP];
    if ([control isKindOfClass:[NSSlider class]]) {     /* it has no baseline */
        row.rowAlignment = NSGridRowAlignmentNone;
        row.yPlacement = NSGridCellPlacementCenter;
    }
    return row;
}

- (NSGridRow *)addButtons:(NSArray<NSButton *> *)buttons
{
    return [self addLabel:nil control:[NSStackView stackViewWithViews:buttons]];
}

static NSTextField *noteText(NSString *text, CGFloat width)
{
    NSTextField *note = [NSTextField wrappingLabelWithString:text];
    note.font = [NSFont systemFontOfSize:NSFont.smallSystemFontSize];
    note.textColor = NSColor.secondaryLabelColor;
    note.selectable = NO;
    note.preferredMaxLayoutWidth = width;
    [note.widthAnchor constraintEqualToConstant:width].active = YES;
    return note;
}

- (NSGridRow *)addNote:(NSString *)text
{
    return [self addRow:@[ [NSGridCell emptyContentView], noteText(text, FIELD_W) ] gap:NOTE_GAP];
}

- (NSGridRow *)addWideNote:(NSString *)text
{
    return [self addWide:noteText(text, LABEL_W + COLUMN_GAP + FIELD_W) gap:NOTE_GAP];
}

- (NSGridRow *)addHeading:(NSString *)text
{
    NSTextField *heading = [NSTextField labelWithString:text];
    heading.font = [NSFont boldSystemFontOfSize:NSFont.systemFontSize];
    [self beginGroup];
    if (_wide) return [self addWide:heading gap:ROW_GAP];
    return [self addRow:@[ [NSGridCell emptyContentView], heading ] gap:ROW_GAP];
}

/* Across both columns. */
- (NSGridRow *)addWide:(NSView *)view gap:(CGFloat)gap
{
    NSGridRow *row = [self addRow:@[ view, [NSGridCell emptyContentView] ] gap:gap];
    [row mergeCellsInRange:NSMakeRange(0, 2)];
    [row cellAtIndex:0].xPlacement = NSGridCellPlacementLeading;
    return row;
}

/* A name that gives way, and buttons after it. */
static NSStackView *nameAndButtons(NSTextField *name, NSArray<NSView *> *after, CGFloat width)
{
    name.lineBreakMode = NSLineBreakByTruncatingMiddle;
    [name setContentCompressionResistancePriority:NSLayoutPriorityDefaultLow
                                   forOrientation:NSLayoutConstraintOrientationHorizontal];
    [name setContentHuggingPriority:1 forOrientation:NSLayoutConstraintOrientationHorizontal];
    NSStackView *row = [NSStackView stackViewWithViews:
        [@[ name ] arrayByAddingObjectsFromArray:after]];
    row.alignment = NSLayoutAttributeFirstBaseline;
    row.distribution = NSStackViewDistributionFill;
    [row.widthAnchor constraintEqualToConstant:width].active = YES;
    return row;
}

- (NSTextField *)addFile:(NSString *)label buttons:(NSArray<NSButton *> *)buttons
{
    NSTextField *name = [NSTextField labelWithString:@"None"];
    [self addLabel:label control:nameAndButtons(name, buttons, FIELD_W)];
    return name;
}

- (NSTextField *)addSlot:(NSString *)name buttons:(NSArray<NSButton *> *)buttons
{
    NSTextField *state = [NSTextField labelWithString:@"Not imported"];
    state.textColor = NSColor.secondaryLabelColor;
    NSTextField *left = [NSTextField labelWithString:name];
    left.toolTip = name;
    [self addWide:nameAndButtons(left, [@[ state ] arrayByAddingObjectsFromArray:buttons],
                                 LABEL_W + COLUMN_GAP + FIELD_W) gap:NOTE_GAP];
    return state;
}

- (NSTextField *)addStatus:(NSString *)name
{
    /* a long name takes another line, its file's name if it ends with one */
    NSTextField *left = [NSTextField labelWithString:name];
    if (left.fittingSize.width > STATUS_W - 4.0) {
        const NSRange file = [name rangeOfString:@" (" options:NSBackwardsSearch];
        if (file.location != NSNotFound)
            name = [name stringByReplacingCharactersInRange:NSMakeRange(file.location, 1) withString:@"\n"];
        left = [NSTextField wrappingLabelWithString:name];
        left.selectable = NO;
        left.preferredMaxLayoutWidth = STATUS_W;
        [left.widthAnchor constraintEqualToConstant:STATUS_W].active = YES;
    }
    NSTextField *state = [NSTextField labelWithString:@""];
    state.textColor = NSColor.secondaryLabelColor;
    state.alignment = NSTextAlignmentRight;
    NSView *both = [[NSView alloc] initWithFrame:NSZeroRect];
    for (NSView *view in @[ left, state ]) {
        view.translatesAutoresizingMaskIntoConstraints = NO;
        [both addSubview:view];
    }
    [NSLayoutConstraint activateConstraints:@[
        [both.widthAnchor constraintEqualToConstant:FIELD_W],
        [left.leadingAnchor constraintEqualToAnchor:both.leadingAnchor],
        [left.topAnchor constraintEqualToAnchor:both.topAnchor],
        [left.bottomAnchor constraintEqualToAnchor:both.bottomAnchor],
        [state.firstBaselineAnchor constraintEqualToAnchor:left.firstBaselineAnchor],
        [state.trailingAnchor constraintEqualToAnchor:both.trailingAnchor],
        [state.leadingAnchor constraintGreaterThanOrEqualToAnchor:left.trailingAnchor constant:COLUMN_GAP],
    ]];
    NSGridRow *row = [self addRow:@[ [NSGridCell emptyContentView], both ] gap:NOTE_GAP];
    row.rowAlignment = NSGridRowAlignmentNone;       /* a plain view has no baseline */
    return state;
}

+ (void)setLabel:(NSGridRow *)row text:(NSString *)text
{
    NSGridCell *cell = [row cellAtIndex:0];
    [cell.contentView removeFromSuperview];
    cell.contentView = leftLabel(text);
}

+ (void)setNote:(NSGridRow *)row text:(NSString *)text
{
    ((NSTextField *)[row cellAtIndex:1].contentView).stringValue = text;
}

- (void)beginGroup
{
    _group = YES;
}
@end

NSPopUpButton *FujiSettingsPopUp(NSArray<NSString *> *titles, NSInteger selected,
                                   id target, SEL action)
{
    NSPopUpButton *popup = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
    [popup addItemsWithTitles:titles];
    if (selected >= 0 && selected < popup.numberOfItems)
        [popup selectItemAtIndex:selected];
    popup.target = target;
    popup.action = action;
    [popup.widthAnchor constraintEqualToConstant:CONTROL_W].active = YES;
    return popup;
}

NSButton *FujiSettingsCheckBox(NSString *title, BOOL checked, id target, SEL action)
{
    NSButton *box = [NSButton checkboxWithTitle:title target:target action:action];
    box.state = checked ? NSControlStateValueOn : NSControlStateValueOff;
    return box;
}

NSTextField *FujiSettingsField(NSString *text, NSString *placeholder,
                                 id target, SEL action)
{
    NSTextField *field = [NSTextField textFieldWithString:text];
    field.placeholderString = placeholder;
    field.target = target;
    field.action = action;
    [field.cell setSendsActionOnEndEditing:YES];
    [field.widthAnchor constraintEqualToConstant:CONTROL_W].active = YES;
    return field;
}

NSString *const FujiSettingsNumberField = @"FujiSettingsNumber";

NSStackView *FujiSettingsNumber(NSInteger tag, id target, SEL action,
                                NSTextField *__strong *field, NSStepper *__strong *stepper)
{
    NSTextField *number = [NSTextField textFieldWithString:@""];
    number.identifier = FujiSettingsNumberField;
    number.alignment = NSTextAlignmentRight;
    [number.cell setSendsActionOnEndEditing:YES];
    [number.widthAnchor constraintEqualToConstant:NUMBER_W].active = YES;
    NSStepper *arrows = [[NSStepper alloc] initWithFrame:NSZeroRect];
    arrows.valueWraps = NO;
    for (NSControl *each in @[ number, arrows ]) {
        each.tag = tag;
        each.target = target;
        each.action = action;
    }
    *field = number;
    *stepper = arrows;
    NSStackView *both = [NSStackView stackViewWithViews:@[ number, arrows ]];
    both.spacing = 4.0;
    return both;
}

NSSlider *FujiSettingsSlider(int value, id target, SEL action)
{
    NSSlider *slider = [NSSlider sliderWithValue:value minValue:0 maxValue:100
                                          target:target action:action];
    [slider.widthAnchor constraintEqualToConstant:CONTROL_W].active = YES;
    return slider;
}
