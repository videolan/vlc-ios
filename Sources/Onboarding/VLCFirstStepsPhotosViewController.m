/*****************************************************************************
 * VLCFirstStepsPhotosViewController
 * VLC for iOS
 *****************************************************************************
 * Copyright (c) 2026 VideoLAN. All rights reserved.
 * $Id$
 *
 * Authors: Diogo Simao Marques <dogo@videolabs.io>
 *
 * Refer to the COPYING file of the official project for license.
 *****************************************************************************/

#import "VLCFirstStepsPhotosViewController.h"
#import "VLC-Swift.h"

@implementation VLCFirstStepsPhotosViewController

- (instancetype)initWithNibName:(NSString *)nibNameOrNil bundle:(NSBundle *)nibBundleOrNil
{
    self = [super initWithNibName:NSStringFromClass([VLCFirstStepsBaseViewController class]) bundle:nibBundleOrNil];
    return self;
}

+ (VLCFirstStepsPage)page
{
    return VLCFirstStepsPagePhotos;
}

+ (NSString *)pageTitleText
{
    return NSLocalizedString(@"FIRST_STEPS_PHOTOS", nil);
}

+ (NSString *)titleText
{
    return NSLocalizedString(@"FIRST_STEPS_PHOTOS_TITLE", nil);
}

+ (NSString *)descriptionText
{
    return NSLocalizedString(@"FIRST_STEPS_PHOTOS_DETAILS", nil);
}

- (void)configurePage
{
    [super configurePage];

    BOOL isDarkTheme = PresentationTheme.current == PresentationTheme.darkTheme;
    UIImage *img = isDarkTheme ? [UIImage imageNamed:@"blackPhotosiPhone"] : [UIImage imageNamed:@"whitePhotosiPhone"];
    for (UIImageView *imageView in self.images) {
        imageView.image = img;
    }
}

@end
