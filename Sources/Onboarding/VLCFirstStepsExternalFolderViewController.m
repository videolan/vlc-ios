/*****************************************************************************
 * VLCFirstStepsExternalFolderViewController
 * VLC for iOS
 *****************************************************************************
 * Copyright (c) 2026 VideoLAN. All rights reserved.
 * $Id$
 *
 * Authors: Diogo Simao Marques <dogo@videolabs.io>
 *
 * Refer to the COPYING file of the official project for license.
 *****************************************************************************/

#import "VLCFirstStepsExternalFolderViewController.h"
#import "VLC-Swift.h"

@implementation VLCFirstStepsExternalFolderViewController

- (instancetype)initWithNibName:(NSString *)nibNameOrNil bundle:(NSBundle *)nibBundleOrNil
{
    self = [super initWithNibName:NSStringFromClass([VLCFirstStepsBaseViewController class]) bundle:nibBundleOrNil];
    return self;
}

+ (VLCFirstStepsPage)page
{
    return VLCFirstStepsPageExternalFolder;
}

+ (NSString *)pageTitleText
{
    return NSLocalizedString(@"FIRST_STEPS_EXTERNAL_FOLDER", nil);
}

+ (NSString *)titleText
{
    return NSLocalizedString(@"FIRST_STEPS_EXTERNAL_FOLDER_TITLE", nil);
}

+ (NSString *)descriptionText
{
    return NSLocalizedString(@"FIRST_STEPS_EXTERNAL_FOLDER_DETAILS", nil);
}

- (void)configurePage
{
    [super configurePage];

    BOOL isDarkTheme = PresentationTheme.current == PresentationTheme.darkTheme;
    UIImage *img = isDarkTheme ? [UIImage imageNamed:@"blackExternalFolderiPhone"] : [UIImage imageNamed:@"whiteExternalFolderiPhone"];
    for (UIImageView *imageView in self.images) {
        imageView.image = img;
    }
}

@end
