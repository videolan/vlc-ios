/*****************************************************************************
 * UIStackView+Orientation.m
 * VLC for iOS
 *****************************************************************************
 * Copyright (c) 2024-2026 VideoLAN. All rights reserved.
 * $Id$
 *
 * Authors: Felix Paul Kühne <fkuehne # videolan org>
 *
 * Refer to the COPYING file of the official project for license.
 *****************************************************************************/

#import "UIStackView+Orientation.h"

@implementation VLCWindowSceneGeometryPreferencesIOS

- (instancetype)initWithInterfaceOrientations:(UIInterfaceOrientationMask)interfaceOrientations
{
    return [[NSClassFromString(@"UIWindowSceneGeometryPreferencesIOS") alloc] initWithInterfaceOrientations:interfaceOrientations];
}

@end
