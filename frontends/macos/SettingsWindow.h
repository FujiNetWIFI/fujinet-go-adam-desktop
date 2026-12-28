/*
 * AdamSettingsWindow -- the Settings window: Machine, Display, Input and
 * FujiNet. See SettingsWindow.m, and settings/ for what every machine shares.
 *
 * Copyright (C) 2026 Thomas Cherryhomes
 * SPDX-License-Identifier: GPL-3.0-or-later
 */
#pragma once

#import "settings/SettingsPanes.h"

#include "adamsession.h"

@interface AdamSettingsWindow : FujiSettingsPanes
- (instancetype)initWithSession:(adamsession *)session;
@end
