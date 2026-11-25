/*****************************************************************************
 * VLCAppDelegate.m
 * VLC for iOS
 *****************************************************************************
 * Copyright (c) 2013-2026 VideoLAN. All rights reserved.
 * $Id$
 *
 * Authors: Felix Paul Kühne <fkuehne # videolan.org>
 *          Gleb Pinigin <gpinigin # gmail.com>
 *          Jean-Romain Prévost <jr # 3on.fr>
 *          Luis Fernandes <zipleen # gmail.com>
 *          Carola Nitz <nitz.carola # googlemail.com>
 *          Tamas Timar <ttimar.vlc # gmail.com>
 *          Tobias Conradi <videolan # tobias-conradi.de>
 *          Soomin Lee <TheHungryBu # gmail.com>
 *          Diogo Simao Marques <dogo@videolabs.io>
 *          Pratik Ray <raypratik365@gmail.com>
 *
 * Refer to the COPYING file of the official project for license.
 *****************************************************************************/

#import "VLCAppDelegate.h"
#import "VLC-Swift.h"
#import "VLCAppSceneDelegate.h"
#import "VLCMLMedia+isWatched.h"
#import "PodcastBackgroundRefresher.h"
#if (TARGET_OS_IOS || TARGET_OS_WATCH) && !NO_WATCH
#import <WatchConnectivity/WatchConnectivity.h>
#endif

@interface VLCAppDelegate ()
{
    BOOL _isComingFromHandoff;
#if (TARGET_OS_IOS || TARGET_OS_WATCH) && !NO_WATCH
    VLCSessionDelegate *sessionDelegate;
# endif
}

@end

@implementation VLCAppDelegate

+ (void)initialize
{
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    NSDictionary *appDefaults = @{kVLCSettingAppTheme : @(kVLCSettingAppThemeSystem),
                                  kVLCSettingMinimizeTabBar: @(YES),
                                  kVLCSettingPasscodeEnableBiometricAuth : @(1),
                                  kVLCSettingContinueAudioInBackgroundKey : @(YES),
                                  kVLCSettingStretchAudio : @(YES),
                                  kVLCSettingDefaultPreampLevel : @(0),
                                  kVLCSettingTextEncoding : kVLCSettingTextEncodingDefaultValue,
                                  kVLCSettingSkipLoopFilter : kVLCSettingSkipLoopFilterNonRef,
                                  kVLCSettingSubtitlesFont : kVLCSettingSubtitlesFontDefaultValue,
                                  kVLCSettingSubtitlesFontColor : kVLCSettingSubtitlesFontColorDefaultValue,
                                  kVLCSettingSubtitlesFontSize : @(kVLCSettingSubtitlesFontSizeDefaultValue),
                                  kVLCSettingSubtitlesBoldFont: kVLCSettingSubtitlesBoldFontDefaultValue,
                                  kVLCSettingSubtitlesInBlackBars : kVLCSettingSubtitlesInBlackBarsDefaultValue,
                                  kVLCSettingDeinterlace : kVLCSettingDeinterlaceDefaultValue,
                                  kVLCSettingHardwareDecoding : kVLCSettingHardwareDecodingDefault,
                                  kVLCSettingNetworkCaching : kVLCSettingNetworkCachingDefaultValue,
                                  kVLCSettingVolumeGesture : @(YES),
                                  kVLCSettingPlayPauseGesture : @(YES),
                                  kVLCSettingBrightnessGesture : @(YES),
                                  kVLCSettingSeekGesture : @(YES),
                                  kVLCSettingCloseGesture : @(YES),
                                  kVLCSettingSnapshotGesture : @(NO),
                                  kVLCSettingPlaybackLongTouchSpeedUp : @(YES),
                                  kVLCSettingVideoFullscreenPlayback : @(YES),
                                  kVLCSettingContinuePlayback : @(1),
                                  kVLCSettingContinueAudioPlayback : @(1),
                                  kVLCSettingWiFiSharingIPv6 : kVLCSettingWiFiSharingIPv6DefaultValue,
                                  kVLCSettingNetworkRTSPTCP : @(NO),
                                  kVLCSettingNetworkRTSPHTTP : @(NO),
                                  kVLCSettingNetworkSatIPChannelListUrl : @"",
                                  kVLCSettingEqualizerProfile : kVLCSettingEqualizerProfileDefaultValue,
                                  kVLCSettingEqualizerProfileDisabled : @(YES),
                                  kVLCSettingPlaybackForwardBackwardEqual: @(YES),
                                  kVLCSettingPlaybackTapSwipeEqual:  @(YES),
                                  kVLCSettingPlaybackForwardSkipLength : kVLCSettingPlaybackForwardSkipLengthDefaultValue,
                                  kVLCSettingPlaybackBackwardSkipLength : kVLCSettingPlaybackBackwardSkipLengthDefaultValue,
                                  kVLCSettingPlaybackForwardSkipLengthSwipe : kVLCSettingPlaybackForwardSkipLengthSwipeDefaultValue,
                                  kVLCSettingPlaybackBackwardSkipLengthSwipe : kVLCSettingPlaybackBackwardSkipLengthSwipeDefaultValue,
                                  kVLCSettingPlaybackLockscreenSkip : @(NO),
                                  kVLCSettingPlaybackRemoteControlSkip : @(NO),
                                  kVLCSettingOpenAppForPlayback : kVLCSettingOpenAppForPlaybackDefaultValue,
                                  kVLCPlayNextItemMode : @(VLCPlayNextItemModeAlways),
                                  kVLCSettingEnableMediaCellTextScrolling : @(NO),
                                  kVLCSettingShowThumbnails : kVLCSettingShowThumbnailsDefaultValue,
                                  kVLCSettingPlayVideoPreviews : kVLCSettingPlayVideoPreviewsDefaultValue,
                                  kVLCSettingShowArtworks : kVLCSettingShowArtworksDefaultValue,
                                  kVLCSettingPlaybackHistory : kVLCSettingPlaybackHistoryDefaultValue,
                                  kVLCSettingShowTransferStatusBanner : kVLCSettingShowTransferStatusBannerDefaultValue,
                                  kVLCSettingBackupMediaLibrary : kVLCSettingBackupMediaLibraryDefaultValue,
                                  kVLCSettingPodcastAutomaticDownloads : kVLCSettingPodcastAutomaticDownloadsDefaultValue,
                                  kVLCSettingPodcastEpisodesPerShow : kVLCSettingPodcastEpisodesPerShowDefaultValue,
                                  kVLCSettingCastingAudioPassthrough : @(NO),
                                  kVLCSettingCastingConversionQuality : @(2),
                                  kVLCForceSMBV1 : @(NO),
                                  kVLCAudioLibraryGridLayoutALBUMS : @(YES),
                                  kVLCAudioLibraryGridLayoutARTISTS : @(YES),
                                  kVLCAudioLibraryGridLayoutGENRES : @(YES),
                                  kVLCVideoLibraryGridLayoutALL_VIDEOS : @(YES),
                                  kVLCVideoLibraryGridLayoutVIDEO_GROUPS : @(YES),
                                  kVLCVideoLibraryGridLayoutVLCMLMediaGroupCollections : @(YES),
                                  kVLCPlayerShouldRememberState: @(YES),
                                  kVLCPlayerIsShuffleEnabled: kVLCPlayerIsShuffleEnabledDefaultValue,
                                  kVLCPlayerIsRepeatEnabled: kVLCPlayerIsRepeatEnabledDefaultValue,
                                  kVLCSettingPlaybackSpeedDefaultValue: @(1.0),
                                  kVLCSettingPlaybackSpeedAppliesToAll: @(NO),
                                  kVLCSettingSaveAudioDelay: @(YES),
                                  kVLCSettingAlwaysPlayURLs: @(NO),
                                  kVLCRestoreLastPlayedMedia: @(NO),
                                  kVLCSettingPlayerControlDuration: kVLCSettingPlayerControlDurationDefaultValue,
                                  kVLCSettingPauseWhenShowingControls: @(NO),
                                  kVLCSettingAutomaticallySyncMediaLibrary : @(-1),
                                  kVLCAudioTabIndex: @(0),
                                  kVLCPlaylistTabIndex: @(0),
    };
    [defaults registerDefaults:appDefaults];
    [VLCPlaybackService migrateToRelativePreampLevel];
}

- (void)setupTabBarAppearance
{
    VLCAppCoordinator *appCoordinator = [VLCAppCoordinator sharedInstance];
    void (^setupAppCoordinator)(void) = ^{
        [appCoordinator setTabBarController:(VLCBottomTabBarController *)self->_window.rootViewController];
    };
    [self validatePasscodeIfNeededWithCompletion:setupAppCoordinator];
}

- (void)configureShortCutItemsWithApplication:(UIApplication *)application
{
    /* add our static shortcut items the dynamic way to ease l10n and dynamic elements to be introduced later */
    UIApplicationShortcutItem *localVideoItem = [[UIApplicationShortcutItem alloc] initWithType:kVLCApplicationShortcutLocalVideo
                                                                                 localizedTitle:NSLocalizedString(@"VIDEO",nil)
                                                                              localizedSubtitle:nil
                                                                                           icon:[UIApplicationShortcutIcon iconWithTemplateImageName:@"Video"]
                                                                                       userInfo:nil];
    UIApplicationShortcutItem *localAudioItem = [[UIApplicationShortcutItem alloc] initWithType:kVLCApplicationShortcutLocalAudio
                                                                                 localizedTitle:NSLocalizedString(@"AUDIO",nil)
                                                                              localizedSubtitle:nil
                                                                                           icon:[UIApplicationShortcutIcon iconWithTemplateImageName:@"Audio"]
                                                                                       userInfo:nil];
    UIApplicationShortcutItem *localplaylistItem = [[UIApplicationShortcutItem alloc] initWithType:kVLCApplicationShortcutPlaylist
                                                                                    localizedTitle:NSLocalizedString(@"PLAYLISTS",nil)
                                                                                 localizedSubtitle:nil
                                                                                              icon:[UIApplicationShortcutIcon iconWithTemplateImageName:@"Playlist"]
                                                                                          userInfo:nil];
    /* iOS shows at most four quick actions and the tab coordinator prepends the dynamic last
       played item once the media library is up, so there is room for three static ones only */
    application.shortcutItems = @[localVideoItem, localAudioItem, localplaylistItem];
}

- (BOOL)application:(UIApplication *)application didFinishLaunchingWithOptions:(NSDictionary *)launchOptions
{
#if TARGET_OS_IOS
#if !NO_WATCH
    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_LOW, 0), ^{
        VLCWatchConnectivityService *watchService = [[VLCWatchConnectivityService alloc] init];
        [watchService transferMediaLibraryFileIfNeeded];
    });
#endif

    self.orientationLock = UIInterfaceOrientationMaskPortrait | UIInterfaceOrientationMaskLandscape;
#endif

    [self configureShortCutItemsWithApplication:application];

    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    [defaults setInteger:([defaults integerForKey:kVLCNumberOfLaunches] + 1) forKey:kVLCNumberOfLaunches];
    VLCKeychainCoordinator *passcodeService = [VLCKeychainCoordinator passcodeService];
    if (![defaults objectForKey:kVLCSettingPasscodeOnKey]) {
        [passcodeService removeSecretAndReturnError:nil];
    }
    [passcodeService updateSecretAccessibility];
    [defaults setBool:passcodeService.hasSecret forKey:kVLCSettingPasscodeOnKey];

    UIApplicationShortcutItem *shortcutItem = launchOptions[UIApplicationLaunchOptionsShortcutItemKey];
    if (shortcutItem) {
        [[VLCAppCoordinator sharedInstance] handleShortcutItem:shortcutItem];
    }

    [[PodcastBackgroundRefresher sharedInstance] registerTasks];

#if (TARGET_OS_IOS || TARGET_OS_WATCH) && !NO_WATCH
    if ([WCSession isSupported]) {
        sessionDelegate = [[VLCSessionDelegate alloc] init];
        [WCSession defaultSession].delegate = sessionDelegate;
        [[WCSession defaultSession] activateSession];

        dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_LOW, 0), ^{
            [[[VLCAppCoordinator sharedInstance] transferController] observeOutstandingWatchTransfers];
        });
    }
#endif

    return YES;
}

#pragma mark - Handoff

#if !TARGET_OS_TV
- (BOOL)application:(UIApplication *)application willContinueUserActivityWithType:(NSString *)userActivityType
{
    return [userActivityType isEqualToString:kVLCUserActivityPlaying];
}

- (BOOL)application:(UIApplication *)application continueUserActivity:(NSUserActivity *)userActivity
 restorationHandler:(void (^)(NSArray<id<UIUserActivityRestoring>> *))restorationHandler
{
    VLCMLMedia *media = [[VLCAppCoordinator sharedInstance] mediaForUserActivity:userActivity];
    if (!media) return NO;

    [self validatePasscodeIfNeededWithCompletion:^{
        [[VLCAppCoordinator sharedInstance] showTabForMedia:media];
        [[VLCPlaybackService sharedInstance] playMedia:media];
    }];
    return YES;
}

- (void)application:(UIApplication *)application didFailToContinueUserActivityWithType:(NSString *)userActivityType
              error:(NSError *)error
{
    if (error.code != NSUserCancelledError){
        //TODO: present alert
    }
}
#endif

- (BOOL)application:(UIApplication *)app openURL:(NSURL *)url options:(NSDictionary<UIApplicationOpenURLOptionsKey,id> *)options
{
    for (id<VLCURLHandler> handler in URLHandlers.handlers) {
        if ([handler canHandleOpenWithUrl:url options:options]) {
            [self validatePasscodeIfNeededWithCompletion:^{
                if (![handler performOpenWithUrl:url options:options]) {
                    APLog(@"Failed to execute %@", url);
                }
            }];
            return YES;
        }
    }
    return NO;
}

- (void)applicationWillResignActive:(UIApplication *)application
{
    if (PasscodeLockController.isEvaluatingBiometricAuthentication) {
        return;
    }

    [self validatePasscodeIfNeededWithCompletion:^{
        //TODO: handle updating the videoview and
        if ([VLCPlaybackService sharedInstance].isPlaying){
            //TODO: push playback
        }
    }];
}

- (void)applicationDidBecomeActive:(UIApplication *)application
{
    if (!_isComingFromHandoff) {
        [[VLCPlaybackService sharedInstance] recoverDisplayedMetadata];
    } else if(_isComingFromHandoff) {
        _isComingFromHandoff = NO;
    }

#if TARGET_OS_IOS
    [self.window.rootViewController setNeedsStatusBarAppearanceUpdate];
#endif
}

- (void)applicationProtectedDataDidBecomeAvailable:(UIApplication *)application
{
    [[VLCKeychainCoordinator passcodeService] updateSecretAccessibility];
}

- (void)applicationWillTerminate:(UIApplication *)application
{
    /* save the playback position before the user kills the app */
    VLCPlaybackService *vps = [VLCPlaybackService sharedInstance];
    if (vps.isPlaying || vps.playerIsSetup) {
        VLCAppCoordinator *appCoordinator = [VLCAppCoordinator sharedInstance];
        [appCoordinator.mediaLibraryService saveMetaDataOf:nil from:vps];
    }

    VLCFavoriteService *fs = [[VLCAppCoordinator sharedInstance] favoriteService];
    [fs storeContentSynchronously];
}

- (void)application:(UIApplication *)application performActionForShortcutItem:(UIApplicationShortcutItem *)shortcutItem completionHandler:(void (^)(BOOL))completionHandler
{
    [[VLCAppCoordinator sharedInstance] handleShortcutItem:shortcutItem];
}

- (id)application:(UIApplication *)application handlerForIntent:(INIntent *)intent
{
    if ([intent isKindOfClass:[INPlayMediaIntent class]] || [intent isKindOfClass:[INAddMediaIntent class]] || [intent isKindOfClass:[INSearchForMediaIntent class]]) {
        return [[SirikitIntentCoordinator alloc] initWithMediaLibraryService: [[VLCAppCoordinator sharedInstance] mediaLibraryService]];;
    }
    return NULL;
}

#pragma mark - pass code validation
- (void)validatePasscodeIfNeededWithCompletion:(void(^)(void))completion
{
    if ([[VLCKeychainCoordinator passcodeService] hasSecret]) {
        //TODO: Dismiss playback
        BOOL allowBiometricAuthentication = [[NSUserDefaults standardUserDefaults] boolForKey:kVLCSettingPasscodeEnableBiometricAuth];

        [[VLCKeychainCoordinator passcodeService] lockApplicationWithAllowBiometricAuthentication:allowBiometricAuthentication
                                                                                       completion:completion];
    } else {
        completion();
    }
}

- (UIInterfaceOrientationMask)application:(UIApplication *)application supportedInterfaceOrientationsForWindow:(UIWindow *)window
{
    return self.orientationLock;
}

#pragma mark - UISceneSession lifecycle

- (UISceneConfiguration *)application:(UIApplication *)application configurationForConnectingSceneSession:(UISceneSession *)connectingSceneSession
                              options:(UISceneConnectionOptions *)options
{
    UISceneSessionRole role = connectingSceneSession.role;
    if ([role isEqualToString:@"CPTemplateApplicationSceneSessionRoleApplication"]) {
        return [[UISceneConfiguration alloc] initWithName:@"VLCCarPlayScene" sessionRole:role];
    }
    if ([role isEqualToString:@"UIWindowSceneSessionRoleExternalDisplayNonInteractive"] ||
        [role isEqualToString:@"UIWindowSceneSessionRoleExternalDisplay"]) {
        return [[UISceneConfiguration alloc] initWithName:@"VLCNonInteractiveWindowScene" sessionRole:role];
    }
    return [[UISceneConfiguration alloc] initWithName:@"VLCDefaultAppScene" sessionRole:role];
}

- (void)application:(UIApplication *)application didDiscardSceneSessions:(NSSet<UISceneSession *> *)sceneSessions
{
}

@end
