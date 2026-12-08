/*****************************************************************************
 * VLCDownloadStatusBanner.m
 * VLC for iOS
 *****************************************************************************
 * Copyright (c) 2026 VideoLAN. All rights reserved.
 * $Id$
 *
 * Authors: Jean-Romain Bouquet <cabbry # icloud.com>
 *
 * Refer to the COPYING file of the official project for license.
 *****************************************************************************/

#import "VLCDownloadStatusBanner.h"
#import "VLCDownloadProgressView.h"
#import "VLC-Swift.h"

@interface VLCDownloadStatusBanner ()
{
    VLCDownloadProgressView *_progressView;
    UIPanGestureRecognizer *_panRecognizer;
}
@end

@implementation VLCDownloadStatusBanner

- (instancetype)initWithFrame:(CGRect)frame
{
    self = [super initWithFrame:frame];
    if (!self) {
        return nil;
    }

    self.layer.masksToBounds = YES;
    self.translatesAutoresizingMaskIntoConstraints = NO;

    _progressView = [[VLCDownloadProgressView alloc] init];
    _progressView.subtitleNumberOfLines = 1;
#if TARGET_OS_TV
    self.layer.cornerRadius = 18.0;
    _progressView.contentInsets = UIEdgeInsetsMake(20, 32, 20, 32);
    [_progressView setTitleFont:[UIFont systemFontOfSize:28.0 weight:UIFontWeightSemibold]
                   subtitleFont:[UIFont systemFontOfSize:22.0 weight:UIFontWeightRegular]];
#else
    self.layer.cornerRadius = 10.0;
    _progressView.contentInsets = UIEdgeInsetsMake(8, 12, 8, 12);
    [_progressView setTitleFontSize:13 subtitleFontSize:11];
#endif
    [self addSubview:_progressView];

    [NSLayoutConstraint activateConstraints:@[
        [_progressView.leadingAnchor constraintEqualToAnchor:self.leadingAnchor],
        [_progressView.trailingAnchor constraintEqualToAnchor:self.trailingAnchor],
        [_progressView.topAnchor constraintEqualToAnchor:self.topAnchor],
        [_progressView.bottomAnchor constraintEqualToAnchor:self.bottomAnchor],
    ]];

    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(handleTap)];
    [self addGestureRecognizer:tap];
    _panRecognizer = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(handlePan:)];
    [self addGestureRecognizer:_panRecognizer];
    self.userInteractionEnabled = YES;
    self.isAccessibilityElement = YES;
    self.accessibilityTraits = UIAccessibilityTraitButton;
    self.accessibilityCustomActions = @[
        [[UIAccessibilityCustomAction alloc] initWithName:NSLocalizedString(@"BUTTON_DISMISS", nil)
                                                   target:self
                                                 selector:@selector(accessibilityDismiss)],
    ];

    [self applyTheme];

    return self;
}

- (void)setTitle:(NSString *)title
{
    _title = title;
    _progressView.title = title;
    self.accessibilityLabel = title;
}

- (void)setBytesText:(NSString *)bytesText
{
    _bytesText = bytesText;
    _progressView.subtitle = bytesText;
}

- (void)setProgress:(CGFloat)progress
{
    _progress = progress;
    _progressView.progress = progress;
}

- (void)setProgressKnown:(BOOL)progressKnown
{
    _progressKnown = progressKnown;
    _progressView.progressKnown = progressKnown;
}

- (void)applyTheme
{
    ColorPalette *colors = PresentationTheme.current.colors;
    self.backgroundColor = [colors.background colorWithAlphaComponent:0.96];
    self.layer.borderColor = [colors.mediaCategorySeparatorColor CGColor];
    CGFloat scale = self.traitCollection.displayScale;
    self.layer.borderWidth = 1.0 / (scale > 0 ? scale : 2.0);
    [_progressView applyTheme];
}

- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection
{
    [super traitCollectionDidChange:previousTraitCollection];
    if (self.traitCollection.displayScale != previousTraitCollection.displayScale) {
        CGFloat scale = self.traitCollection.displayScale;
        self.layer.borderWidth = 1.0 / (scale > 0 ? scale : 2.0);
    }
}

- (void)handleTap
{
    if (self.onTap) {
        self.onTap();
    }
}

- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gestureRecognizer
{
    if (gestureRecognizer != _panRecognizer) {
        return [super gestureRecognizerShouldBegin:gestureRecognizer];
    }
    CGPoint velocity = [_panRecognizer velocityInView:self];
    return fabs(velocity.x) > fabs(velocity.y);
}

- (void)handlePan:(UIPanGestureRecognizer *)recognizer
{
    CGFloat width = CGRectGetWidth(self.bounds);
    if (width <= 0.0) {
        return;
    }
    CGFloat translation = [recognizer translationInView:self.superview].x;

    switch (recognizer.state) {
        case UIGestureRecognizerStateBegan:
        case UIGestureRecognizerStateChanged:
            self.transform = CGAffineTransformMakeTranslation(translation, 0.0);
            self.alpha = 1.0 - fmin(fabs(translation) / width, 1.0);
            break;
        case UIGestureRecognizerStateEnded: {
            CGFloat velocity = [recognizer velocityInView:self.superview].x;
            BOOL dismiss = fabs(velocity) > 500.0 ? velocity * translation > 0.0 : fabs(translation) > width * 0.3;
            if (dismiss) {
                [self dismissAnimated];
            } else {
                [self restorePosition];
            }
            break;
        }
        default:
            [self restorePosition];
            break;
    }
}

- (void)restorePosition
{
    [UIView animateWithDuration:0.25
                          delay:0.0
         usingSpringWithDamping:1.0
          initialSpringVelocity:0.0
                        options:UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionBeginFromCurrentState
                     animations:^{
        self.transform = CGAffineTransformIdentity;
        self.alpha = 1.0;
    } completion:nil];
}

- (void)dismissAnimated
{
    CGFloat offset = self.transform.tx;
    CGAffineTransform target = self.transform;
    if (offset != 0.0 && !UIAccessibilityIsReduceMotionEnabled()) {
        CGFloat distance = CGRectGetWidth(self.superview.bounds);
        target = CGAffineTransformMakeTranslation(offset > 0.0 ? distance : -distance, 0.0);
    }
    [UIView animateWithDuration:0.2
                          delay:0.0
                        options:UIViewAnimationOptionCurveEaseOut | UIViewAnimationOptionBeginFromCurrentState
                     animations:^{
        self.transform = target;
        self.alpha = 0.0;
    } completion:^(BOOL finished) {
        if (self.onDismiss) {
            self.onDismiss();
        }
        UIAccessibilityPostNotification(UIAccessibilityLayoutChangedNotification, nil);
    }];
}

- (BOOL)accessibilityDismiss
{
    [self dismissAnimated];
    return YES;
}

@end
