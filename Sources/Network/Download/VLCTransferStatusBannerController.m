/*****************************************************************************
 * VLCTransferStatusBannerController.m
 * VLC for iOS
 *****************************************************************************
 * Copyright (c) 2026 VideoLAN. All rights reserved.
 * $Id$
 *
 * Authors: Felix Paul Kühne <fkuehne # videolan.org>
 *
 * Refer to the COPYING file of the official project for license.
 *****************************************************************************/

#import "VLCTransferStatusBannerController.h"
#import "VLCDownloadStatusBanner.h"
#import "VLCTransferController.h"
#import "VLCTransferItem.h"
#import "VLCAppCoordinator.h"

@interface VLCTransferStatusBannerController ()
{
    __weak UIView *_containerView;
    __weak id<VLCTransferStatusBannerControllerDelegate> _delegate;

    VLCDownloadStatusBanner *_banner;
    NSLayoutConstraint *_bottomConstraint;
    NSLayoutConstraint *_bannerTopConstraint;
    BOOL _hideScheduled;
    BOOL _dismissed;
    BOOL _enabled;
}
@end

#if !TARGET_OS_TV
@interface VLCTransferStatusBannerController () <UIContextMenuInteractionDelegate>
@end
#endif

@implementation VLCTransferStatusBannerController

- (instancetype)initWithContainerView:(UIView *)containerView
                             delegate:(id<VLCTransferStatusBannerControllerDelegate>)delegate
{
    self = [super init];
    if (self) {
        _containerView = containerView;
        _delegate = delegate;
        _enabled = [[NSUserDefaults standardUserDefaults] boolForKey:kVLCSettingShowTransferStatusBanner];

        _bannerLayoutGuide = [[UILayoutGuide alloc] init];
        [containerView addLayoutGuide:_bannerLayoutGuide];
        NSLayoutConstraint *collapsedConstraint = [_bannerLayoutGuide.topAnchor constraintEqualToAnchor:containerView.bottomAnchor];
        collapsedConstraint.priority = UILayoutPriorityDefaultLow;
        [NSLayoutConstraint activateConstraints:@[
            [_bannerLayoutGuide.leadingAnchor constraintEqualToAnchor:containerView.leadingAnchor],
            [_bannerLayoutGuide.trailingAnchor constraintEqualToAnchor:containerView.trailingAnchor],
            [_bannerLayoutGuide.bottomAnchor constraintEqualToAnchor:containerView.bottomAnchor],
            collapsedConstraint,
        ]];

        NSNotificationCenter *notificationCenter = [NSNotificationCenter defaultCenter];
        [notificationCenter addObserver:self
                               selector:@selector(transferStateDidChange:)
                                   name:VLCTransferControllerStateDidChangeNotification
                                 object:nil];
        [notificationCenter addObserver:self
                               selector:@selector(themeDidChange:)
                                   name:kVLCThemeDidChangeNotification
                                 object:nil];
        [notificationCenter addObserver:self
                               selector:@selector(userDefaultsDidChange:)
                                   name:NSUserDefaultsDidChangeNotification
                                 object:nil];
    }
    return self;
}

- (void)userDefaultsDidChange:(NSNotification *)notification
{
    BOOL enabled = [[NSUserDefaults standardUserDefaults] boolForKey:kVLCSettingShowTransferStatusBanner];
    if (enabled == _enabled) {
        return;
    }
    _enabled = enabled;
    [self _updateBanner];
}

- (void)transferStateDidChange:(NSNotification *)notification
{
    [self _updateBanner];
}

- (void)themeDidChange:(NSNotification *)notification
{
    [_banner applyTheme];
}

- (void)_updateBanner
{
    VLCTransferController *tc = [[VLCAppCoordinator sharedInstance] transferController];
    NSArray<VLCTransferItem *> *items = tc.inProgressItems;
    NSUInteger totalCount = items.count;

    if (totalCount == 0) {
        _dismissed = NO;
        [self _scheduleHide];
        return;
    }
    if (_dismissed) {
        return;
    }
    if (!_enabled) {
        [self _hideBanner];
        return;
    }
    _hideScheduled = NO;
    [self _ensureBannerInstalled];

    long long received = 0, expected = 0;
    BOOL haveActive = NO, allActiveSizeKnown = YES;
    for (VLCTransferItem *item in items) {
        if (!item.active) {
            continue;
        }
        haveActive = YES;
        if (!item.sizeKnown) {
            allActiveSizeKnown = NO;
        }
        received += item.receivedBytes;
        expected += item.expectedBytes;
    }

    if (totalCount > 1) {
        _banner.title = [NSString stringWithFormat:NSLocalizedString(@"TRANSFERS_COUNT_FORMAT", nil), (unsigned long)totalCount];
    } else {
        _banner.title = items.firstObject.displayName ?: NSLocalizedString(@"TRANSFERS_IN_PROGRESS", nil);
    }

    BOOL progressKnown = haveActive && allActiveSizeKnown && expected > 0;
    _banner.progressKnown = progressKnown;
    if (progressKnown) {
        _banner.progress = fmin(fmax((CGFloat)received / (CGFloat)expected, 0.0), 1.0);
    }
    _banner.bytesText = haveActive ? [VLCTransferItem byteProgressStringForReceived:received expected:expected] : nil;
}

- (void)_scheduleHide
{
    if (!_banner || _hideScheduled) {
        return;
    }
    _hideScheduled = YES;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(1.5 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (!self->_hideScheduled) {
            return;
        }
        VLCTransferController *tc = [[VLCAppCoordinator sharedInstance] transferController];
        if (tc.inProgressItems.count > 0) {
            self->_hideScheduled = NO;
            [self _updateBanner];
            return;
        }
        [self _hideBanner];
    });
}

- (void)_dismissBanner
{
    _dismissed = YES;
    _hideScheduled = NO;
    [self _hideBanner];
}

- (void)_hideBanner
{
    VLCDownloadStatusBanner *banner = _banner;
    if (!banner) {
        return;
    }
    [UIView animateWithDuration:0.25 animations:^{
        banner.alpha = 0.0;
        self->_bannerTopConstraint.active = NO;
        [self->_containerView layoutIfNeeded];
    } completion:^(BOOL finished) {
        if (banner.alpha == 0.0) {
            [banner removeFromSuperview];
            if (self->_banner == banner) {
                self->_banner = nil;
                self->_bottomConstraint = nil;
                self->_bannerTopConstraint = nil;
            }
        }
        self->_hideScheduled = NO;
    }];
}

- (void)_ensureBannerInstalled
{
    UIView *container = _containerView;
    if (!container) {
        return;
    }
    if (_banner && _banner.superview == container) {
        return;
    }
    if (!_banner) {
        VLCDownloadStatusBanner *banner = [[VLCDownloadStatusBanner alloc] init];
        banner.alpha = 0.0;
        __weak typeof(self) weakSelf = self;
        if ([_delegate respondsToSelector:@selector(transferStatusBannerWasTapped:)]) {
            banner.onTap = ^{
                typeof(self) strongSelf = weakSelf;
                if (!strongSelf) {
                    return;
                }
                [strongSelf->_delegate transferStatusBannerWasTapped:strongSelf];
            };
#if !TARGET_OS_TV
            [banner addInteraction:[[UIContextMenuInteraction alloc] initWithDelegate:self]];
            banner.accessibilityCustomActions = [banner.accessibilityCustomActions arrayByAddingObject:
                [[UIAccessibilityCustomAction alloc] initWithName:NSLocalizedString(@"TRANSFER_BANNER_DONT_SHOW_AGAIN", nil)
                                                    actionHandler:^BOOL(UIAccessibilityCustomAction *action) {
                    [[NSUserDefaults standardUserDefaults] setBool:NO forKey:kVLCSettingShowTransferStatusBanner];
                    UIAccessibilityPostNotification(UIAccessibilityLayoutChangedNotification, nil);
                    return YES;
                }]];
#endif
        } else {
            banner.userInteractionEnabled = NO;
        }
        banner.onDismiss = ^{
            [weakSelf _dismissBanner];
        };
        _banner = banner;
    }
    [container addSubview:_banner];
    UILayoutGuide *safeAreaLayoutGuide = [self _safeAreaLayoutGuideForContainer:container];

#if TARGET_OS_TV
    NSLayoutConstraint *heightConstraint = [_banner.heightAnchor constraintEqualToConstant:120.0];
    heightConstraint.priority = UILayoutPriorityDefaultHigh;

    [NSLayoutConstraint activateConstraints:@[
        [_banner.centerXAnchor constraintEqualToAnchor:safeAreaLayoutGuide.centerXAnchor],
        [_banner.widthAnchor constraintEqualToAnchor:safeAreaLayoutGuide.widthAnchor multiplier:0.5],
        heightConstraint,
    ]];
#else
    NSLayoutConstraint *heightConstraint = [_banner.heightAnchor constraintEqualToConstant:68.0];
    heightConstraint.priority = UILayoutPriorityDefaultHigh;

    [NSLayoutConstraint activateConstraints:@[
        [_banner.leadingAnchor constraintEqualToAnchor:safeAreaLayoutGuide.leadingAnchor constant:12],
        [_banner.trailingAnchor constraintEqualToAnchor:safeAreaLayoutGuide.trailingAnchor constant:-12],
        heightConstraint,
    ]];
#endif
    [self refreshBottomAnchor];
    [container layoutIfNeeded];

    _bannerTopConstraint = [_bannerLayoutGuide.topAnchor constraintEqualToAnchor:_banner.topAnchor];
    _bannerTopConstraint.active = YES;

    VLCDownloadStatusBanner *banner = _banner;
    [UIView animateWithDuration:0.2 animations:^{
        banner.alpha = 1.0;
        [container layoutIfNeeded];
    }];
}

- (void)refreshBottomAnchor
{
    UIView *container = _containerView;
    if (!_banner || !container) {
        return;
    }
    _bottomConstraint.active = NO;
    NSLayoutYAxisAnchor *anchor = nil;
    if ([_delegate respondsToSelector:@selector(bottomAnchorForTransferStatusBanner:)]) {
        anchor = [_delegate bottomAnchorForTransferStatusBanner:self];
    }
    if (!anchor) {
        anchor = [self _safeAreaLayoutGuideForContainer:container].bottomAnchor;
    }
    _bottomConstraint = [_banner.bottomAnchor constraintEqualToAnchor:anchor constant:-8];
    _bottomConstraint.active = YES;
}

- (UILayoutGuide *)_safeAreaLayoutGuideForContainer:(UIView *)container
{
    UILayoutGuide *guide = nil;
    if ([_delegate respondsToSelector:@selector(safeAreaLayoutGuideForTransferStatusBanner:)]) {
        guide = [_delegate safeAreaLayoutGuideForTransferStatusBanner:self];
    }
    return guide ?: container.safeAreaLayoutGuide;
}

#if !TARGET_OS_TV
- (UIContextMenuConfiguration *)contextMenuInteraction:(UIContextMenuInteraction *)interaction
                        configurationForMenuAtLocation:(CGPoint)location
{
    return [UIContextMenuConfiguration configurationWithIdentifier:nil
                                                   previewProvider:nil
                                                    actionProvider:^UIMenu *(NSArray<UIMenuElement *> *suggestedActions) {
        UIAction *showTransfers = [UIAction actionWithTitle:NSLocalizedString(@"SHOW_TRANSFERS", nil)
                                                      image:nil
                                                 identifier:nil
                                                    handler:^(UIAction *action) {
            [self->_delegate transferStatusBannerWasTapped:self];
        }];
        UIAction *dontShowAgain = [UIAction actionWithTitle:NSLocalizedString(@"TRANSFER_BANNER_DONT_SHOW_AGAIN", nil)
                                                      image:nil
                                                 identifier:nil
                                                    handler:^(UIAction *action) {
            [[NSUserDefaults standardUserDefaults] setBool:NO forKey:kVLCSettingShowTransferStatusBanner];
        }];
        return [UIMenu menuWithChildren:@[showTransfers, dontShowAgain]];
    }];
}
#endif

@end
