/*****************************************************************************
 * VLCPlaybackService.m
 * VLC for iOS
 *****************************************************************************
 * Copyright (c) 2013-2026 VLC authors and VideoLAN
 * $Id$
 *
 * Authors: Felix Paul Kühne <fkuehne # videolan.org>
 *          Carola Nitz <caro # videolan.org>
 *          Gleb Pinigin <gpinigin # gmail.com>
 *          Pierre Sagaspe <pierre.sagaspe # me.com>
 *          Tobias Conradi <videolan # tobias-conradi.de>
 *          Sylver Bruneau <sylver.bruneau # gmail dot com>
 *          Winston Weinert <winston # ml1 dot net>
 *          Maxime Chapelet <umxprime # videolabs.io>
 *          Diogo Simao Marques <dogo@videolabs.io>
 *          Pratik Ray <raypratik365@gmail.com>
 *
 * Refer to the COPYING file of the official project for license.
 *****************************************************************************/

#import "VLCPlaybackService.h"
#import <AVFoundation/AVFoundation.h>
#import <MediaPlayer/MediaPlayer.h>
#if !TARGET_OS_WATCH
#import <Photos/Photos.h>
#endif
#import "VLCMetadata.h"
#import "VLCPlaceholderArtwork.h"
#import "VLCMigrationCursor.h"

#if !TARGET_OS_WATCH
#import "VLCPlayerDisplayController.h"
#import "VLCAppCoordinator.h"
#import "UIApplication+VLCTopViewController.h"
#endif

#import <stdatomic.h>

#import "VLCMLMedia+Podcast.h"
#import "VLCMLMedia+isWatched.h"

#import "VLC-Swift.h"
#import "VLCMediaList+M3U.h"

NSString *const VLCPlaybackServicePlaybackDidStart = @"VLCPlaybackServicePlaybackDidStart";
NSString *const VLCPlaybackServicePlaybackDidPause = @"VLCPlaybackServicePlaybackDidPause";
NSString *const VLCPlaybackServicePlaybackDidResume = @"VLCPlaybackServicePlaybackDidResume";
NSString *const VLCPlaybackServicePlaybackWillStop = @"VLCPlaybackServicePlaybackWillStop";
NSString *const VLCPlaybackServicePlaybackDidStop = @"VLCPlaybackServicePlaybackDidStop";
NSString *const VLCPlaybackServicePlaybackMetadataDidChange = @"VLCPlaybackServicePlaybackMetadataDidChange";
NSString *const VLCPlaybackServicePlaybackRateDidChange = @"VLCPlaybackServicePlaybackRateDidChange";
NSString *const VLCPlaybackServicePlaybackDidFail = @"VLCPlaybackServicePlaybackDidFail";
NSString *const VLCPlaybackServicePlaybackPositionUpdated = @"VLCPlaybackServicePlaybackPositionUpdated";
NSString *const VLCPlaybackServicePlaybackModeUpdated = @"VLCPlaybackServicePlaybackModeUpdated";
NSString *const VLCPlaybackServiceShuffleModeUpdated = @"VLCPlaybackServiceShuffleModeUpdated";
NSString *const VLCPlaybackServiceMediaListDidChange = @"VLCPlaybackServiceMediaListDidChange";
NSString *const VLCPlaybackServiceMediaDurationDidChange = @"VLCPlaybackServiceMediaDurationDidChange";
NSString *const VLCPlaybackServicePlaybackDidMoveOnToNextItem = @"VLCPlaybackServicePlaybackDidMoveOnToNextItem";
NSString *const VLCPlaybackServicePlaybackDidStopFailed = @"VLCPlaybackServicePlaybackDidStopFailed";
NSString *const VLCPlaybackServiceSleepTimerDidChange = @"VLCPlaybackServiceSleepTimerDidChange";
NSString *const VLCLastPlaylistPlayedMedia = @"LastPlaylistPlayedMedia";

static const float kVLCPlaybackRateMinimum = 0.25f;
static const float kVLCPlaybackRateMaximum = 8.0f;
/* libvlc's equalizer scales the dry signal by 0.25 (-12 dB) */
static const float kVLCEqualizerUnityPreamp = 12.0f;
static const NSInteger kVLCPreampLevelMinimum = -12;

#if TARGET_OS_TV
@interface VLCPlaybackService () <VLCMediaPlayerDelegate, VLCMediaDelegate, VLCMediaListPlayerDelegate, VLCDrawable, VLCPictureInPictureDrawable>
#elif TARGET_OS_WATCH
@interface VLCPlaybackService () <VLCMediaPlayerDelegate, VLCMediaDelegate, VLCMediaListPlayerDelegate>
#else
@interface VLCPlaybackService () <VLCMediaPlayerDelegate, VLCMediaDelegate, VLCMediaListPlayerDelegate, VLCDrawable, VLCPictureInPictureDrawable>
#endif
{
    VLCMediaPlayer *_backgroundDummyPlayer;
    VLCMediaPlayer *_mediaPlayer;
    VLCMediaListPlayer *_listPlayer;
    NSArray *_listPlayerOptions;
    BOOL _shouldResumePlaying;
    BOOL _sessionWillRestart;
    NSUInteger _consecutivePlaybackFailures;
    VLCMedia *_openedMedia;
    VLCMediaPlayerTrack *videoTrack;

    NSString *_pathToExternalSubtitlesFile;
    int _itemInMediaListToBePlayedFirst;
    NSTimer *_sleepTimer;

    BOOL _isInFillToScreen;
    NSInteger _previousAspectRatio;

    UIView *_videoOutputViewWrapper API_UNAVAILABLE(watchos);
    UIView *_actualVideoOutputView API_UNAVAILABLE(watchos);
    UIView *_preBackgroundWrapperView API_UNAVAILABLE(watchos);

    int _majorPositionChangeInProgress;
    float _positionToRestore;
    float _startPosition;
    BOOL _externalAudioPlaybackDeviceConnected;
    BOOL _pausedOnCork;

    NSLock *_playbackSessionManagementLock;

    void (^_playbackCompletion)(BOOL success);
    BOOL _lastPlaybackFailed;
#if !TARGET_OS_WATCH
    VLCDialogProvider *_dialogProvider;
    VLCCustomDialogRendererHandler *_customDialogHandler;
    VLCDialogProvider *_playerDialogProvider;
    VLCCustomDialogRendererHandler *_playerDialogHandler;
#else
    CustomSwiftUIDialogObjCBridge *_swiftUIDialogProvider;
#endif
    VLCPlayerDisplayController *_playerDisplayController;

    NSMutableArray *_openedLocalURLs;
    NSMutableDictionary<NSURL *, NSString *> *_httpAuthTokens;

    NSInteger _currentIndex;
    VLCMLMedia *_currentlyPlayingLibraryMedia;
    NSURL *_metadataMediaURL;
    NSMutableArray *_shuffledOrder;
    VLCMedia *_lastDurationMedia;
    NSString *_lastQueueDuration;

    BOOL _openInMiniPlayer;
    NSString *_primaryVideoSubtitleTrackId;
    NSString *_secondaryVideoSubtitleTrackId;
    BOOL _pendingSubtitleSlaveSelection;
    BOOL _needsMediaListSave;
    BOOL _needsInitialPlayback;
}

#if !TARGET_OS_WATCH
@property (weak, atomic) id<VLCPictureInPictureWindowControlling> pipController;
@property (atomic) BOOL isPipEnabled;
@property (atomic) id<VLCPictureInPictureMediaControlling> mediaController;
#endif

@end

@implementation VLCPlaybackService

#pragma mark instance management

+ (VLCPlaybackService *)sharedInstance
{
    static VLCPlaybackService *sharedInstance = nil;
    static dispatch_once_t pred;

    dispatch_once(&pred, ^{
        sharedInstance = [VLCPlaybackService new];
    });

    return sharedInstance;
}

+ (void)migrateToRelativePreampLevel
{
    if (![VLCMigrationCursor isStepPending:VLCMigrationStepRelativePreampLevel]) {
        return;
    }

    NSUserDefaults *userDefaults = [NSUserDefaults standardUserDefaults];
    NSDictionary *persistentDomain = [userDefaults persistentDomainForName:[NSBundle mainBundle].bundleIdentifier];
    NSNumber *storedLevel = persistentDomain[kVLCSettingDefaultPreampLevel];
    if (storedLevel) {
        NSInteger preampLevel = MAX(storedLevel.integerValue - (NSInteger)kVLCEqualizerUnityPreamp, kVLCPreampLevelMinimum);
        [userDefaults setInteger:preampLevel forKey:kVLCSettingDefaultPreampLevel];
    }
    [VLCMigrationCursor completeStep:VLCMigrationStepRelativePreampLevel];
}

- (void)dealloc
{
#if !TARGET_OS_WATCH
    _dialogProvider = nil;
#else
    _swiftUIDialogProvider = nil;
#endif

    for (NSURL *url in _openedLocalURLs) {
        [url stopAccessingSecurityScopedResource];
    }
    _openedLocalURLs = nil;

    @try {
        [_mediaPlayer removeObserver:self forKeyPath:@"time"];
    }
    @catch (NSException *exception) {
        APLog(@"media player failed to remove time observer");
    }

    _backgroundDummyPlayer = nil;
    _mediaPlayer = nil;
    _listPlayer = nil;
}

- (instancetype)init
{
    self = [super init];
    if (self) {
        _fullscreenSessionRequested = YES;
        _startPosition = -1.;
        // listen to audiosessions and appkit callback
        NSNotificationCenter *defaultCenter = [NSNotificationCenter defaultCenter];
        [defaultCenter addObserver:self selector:@selector(audioSessionRouteChange:)
                              name:AVAudioSessionRouteChangeNotification object:nil];

        // appkit because we neeed to know when we go to background in order to stop the video, so that we don't crash
#if !TARGET_OS_WATCH
        [defaultCenter addObserver:self selector:@selector(applicationWillResignActive:)
                              name:UIApplicationWillResignActiveNotification object:nil];
        [defaultCenter addObserver:self selector:@selector(applicationDidEnterBackground:)
                              name:UIApplicationDidEnterBackgroundNotification object:nil];
        [defaultCenter addObserver:self selector:@selector(applicationWillEnterForeground:)
                              name:UIApplicationWillEnterForegroundNotification object:nil];
#else
        _swiftUIDialogProvider = [CustomSwiftUIDialogObjCBridge new];
#endif
        _metadata = [VLCMetaData new];
        _playbackSessionManagementLock = [[NSLock alloc] init];
        _shuffleMode = NO;
        _shuffledList = nil;
        _shuffledOrder = [[NSMutableArray alloc] init];

        _mediaList = [[VLCMediaList alloc] init];

        _openedLocalURLs = [[NSMutableArray alloc] init];
        _httpAuthTokens = [[NSMutableDictionary alloc] init];
        dispatch_async(dispatch_get_main_queue(), ^{
            self->_externalAudioPlaybackDeviceConnected = [self isExternalAudioPlaybackDeviceConnected];
        });
    }
    return self;
}

#pragma mark - playback management

- (void)addAudioToCurrentPlaybackFromURL:(NSURL *)audioURL
{
    [_mediaPlayer addPlaybackSlave:audioURL type:VLCMediaPlaybackSlaveTypeAudio enforce:YES];
}

- (void)addSubtitlesToCurrentPlaybackFromURL:(NSURL *)subtitleURL
{
    if ([_mediaPlayer addPlaybackSlave:subtitleURL type:VLCMediaPlaybackSlaveTypeSubtitle enforce:YES] == 0) {
        _pendingSubtitleSlaveSelection = YES;
    }
}

- (void)playMediaList:(VLCMediaList *)mediaList firstIndex:(NSInteger)index subtitlesFilePath:(NSString * _Nullable)subsFilePath
{
    [self playMediaList: mediaList firstIndex: index subtitlesFilePath: subsFilePath completion: nil];
}

- (void)playMediaList:(VLCMediaList *)mediaList firstIndex:(NSInteger)index subtitlesFilePath:(NSString * _Nullable)subsFilePath completion:(void (^ __nullable)(BOOL success))completion
{
    _playbackCompletion = completion;
    self.mediaList = mediaList;
    _itemInMediaListToBePlayedFirst = (int)index;
    _pathToExternalSubtitlesFile = subsFilePath;

    _sessionWillRestart = _playerIsSetup;
    _playerIsSetup ? [self _stopPlayback] : [self startPlayback];

#if TARGET_OS_TV
    VLCFullscreenMovieTVViewController *movieVC = [VLCFullscreenMovieTVViewController fullscreenMovieTVViewController];

    if (![movieVC isBeingPresented]) {
        [[UIApplication sharedApplication].topViewController presentViewController:movieVC
                                                                          animated:YES
                                                                        completion:nil];
    }
#endif
}

- (void)addHTTPAuthToken:(NSString *)token forOrigin:(NSURL *)origin
{
    _httpAuthTokens[origin] = token;
    [_listPlayer.mediaPlayer.libraryInstance addHTTPAuthToken:token forOrigin:origin realm:nil scopes:nil];
}

-(void)configurePlaybackWithMediaAtIndex:(NSInteger)index fromMediaList:(VLCMediaList *)mediaList
{
    self.mediaList = mediaList;
    _itemInMediaListToBePlayedFirst = (int)index;
    _currentIndex = (int)index;
    [self _setupPlayer];
    [_listPlayer.mediaPlayer setMedia:[mediaList mediaAtIndex:index]];
    _needsInitialPlayback = YES;
}

- (VLCTime *)playedTime
{
    return [_mediaPlayer time];
}

#if !TARGET_OS_WATCH
- (void)setupDialogProvider
{
    if (_dialogProvider) {
        return;
    }
    _dialogProvider = [[VLCDialogProvider alloc] initWithLibrary:[VLCLibrary sharedLibrary] customUI:YES];
    _customDialogHandler = [[VLCCustomDialogRendererHandler alloc]
                            initWithDialogProvider:_dialogProvider];
    _dialogProvider.customRenderer = _customDialogHandler;
}

- (void)setupPlayerDialogProviderIfNeeded
{
    /* a player created with custom options runs on its own libVLC instance,
     * which needs its own dialog provider to show login or certificate prompts */
    VLCLibrary *library = _mediaPlayer.libraryInstance;
    if (_playerDialogProvider || !library || library == [VLCLibrary sharedLibrary]) {
        return;
    }
    _playerDialogProvider = [[VLCDialogProvider alloc] initWithLibrary:library customUI:YES];
    _playerDialogHandler = [[VLCCustomDialogRendererHandler alloc]
                            initWithDialogProvider:_playerDialogProvider];
    _playerDialogProvider.customRenderer = _playerDialogHandler;
}
#endif

- (void)releaseListPlayer
{
    @try {
        [_mediaPlayer removeObserver:self forKeyPath:@"time"];
    }
    @catch (NSException *exception) {
        APLog(@"media player failed to remove time observer");
    }
    _mediaPlayer.delegate = nil;
    _listPlayer.delegate = nil;

    __block VLCMediaListPlayer *oldListPlayer = _listPlayer;
    __block VLCMediaPlayer *oldMediaPlayer = _mediaPlayer;
    _mediaPlayer = nil;
    _listPlayer = nil;
    _listPlayerOptions = nil;
    _pausedOnCork = NO;
#if TARGET_OS_IOS
    _mediaController = nil;
#endif
#if !TARGET_OS_WATCH
    _playerDialogProvider = nil;
    _playerDialogHandler = nil;
#endif
    dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        oldListPlayer = nil;
        oldMediaPlayer = nil;
    });
}

- (void)startPlayback
{
    [self _setupPlayer];
    [self _playNewMedia];
}

- (void)_setupPlayer
{
    APLog(@"Starting playback");
    if (_playerIsSetup) {
        APLog(@"%s: player is already setup, bailing out", __PRETTY_FUNCTION__);
        return;
    }

#if !TARGET_OS_WATCH
    [self setupDialogProvider];
#endif

    BOOL ret = [_playbackSessionManagementLock tryLock];
    if (!ret) {
        APLog(@"%s: locking failed", __PRETTY_FUNCTION__);
        return;
    }

    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];

    if (!self.mediaList) {
        APLog(@"%s: no URL and no media list set, stopping playback", __PRETTY_FUNCTION__);
        [_playbackSessionManagementLock unlock];
        [self _stopPlayback];
        return;
    }

    /* video decoding permanently fails if we don't provide a UIView to draw into on init
     * hence we provide one which is not attached to any view controller for off-screen drawing
     * and disable video decoding once playback started */
    CGRect defaultVoutFrame;
#if TARGET_OS_VISION
    defaultVoutFrame = [[[[UIApplication sharedApplication] delegate] window] bounds];
    
#elif TARGET_OS_IOS || TARGET_OS_TV
    /* TODO: Modernization - UIScreen.mainScreen assumes a single display and is read before any window
     * exists. The off-screen vout view only needs a non-degenerate size, so this should take the bounds
     * of the window the player will be presented in: add a -setupVideoOutputWithBounds: entry point and
     * call it from the scene once a UIWindowScene is connected. */
    defaultVoutFrame = [UIScreen mainScreen].bounds;

    if (!_actualVideoOutputView) {
        _actualVideoOutputView = [[UIView alloc] initWithFrame:defaultVoutFrame];
        _actualVideoOutputView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
        _actualVideoOutputView.autoresizesSubviews = YES;
    }
#endif
    /* the chromecast and audio options cannot be set per media, so we need to set it per
     * media player instance however, potentially initialising an additional library instance
     * for this is costly, so this should be done only if needed */
    NSUserDefaults *userDefaults = [NSUserDefaults standardUserDefaults];

    BOOL audioTimeStretch = [[userDefaults objectForKey:kVLCSettingStretchAudio] boolValue];
    
    NSMutableArray *libVLCOptions = [NSMutableArray array];
#if TARGET_OS_IOS
    BOOL chromecastPassthrough = [[userDefaults objectForKey:kVLCSettingCastingAudioPassthrough] boolValue];
    int chromecastQuality = [[userDefaults objectForKey:kVLCSettingCastingConversionQuality] intValue];
    if (chromecastPassthrough) {
        [libVLCOptions addObject:[@"--" stringByAppendingString:kVLCSettingCastingAudioPassthrough]];
    }
    if (chromecastQuality != 2) {
        [libVLCOptions addObject:[NSString stringWithFormat:@"--%@=%i", kVLCSettingCastingConversionQuality, chromecastQuality]];
    }
#endif
    if (!audioTimeStretch) {
        [libVLCOptions addObject:[NSString stringWithFormat:@"--no-%@", kVLCSettingStretchAudio]];
    }
#if !TARGET_OS_WATCH
    if (![[userDefaults objectForKey:kVLCSettingSubtitlesInBlackBars] boolValue]) {
        [libVLCOptions addObject:[NSString stringWithFormat:@"--%@=0", kVLCSettingSubtitlesInBlackBars]];
    }
#endif

    /* the options are only applied when the player is created, so recreate it
     * if they changed since then, e.g. after a setting was toggled */
    if (_listPlayer && ![_listPlayerOptions isEqualToArray:libVLCOptions]) {
        APLog(@"libVLC options changed, recreating the list player");
        [self releaseListPlayer];
    }

    if (!_listPlayer) {
        NSUInteger optionCount = libVLCOptions.count;
        APLog(@"no list player found, creating with %lu options", optionCount);
        if (optionCount > 0) {
            _listPlayer = [[VLCMediaListPlayer alloc] initWithOptions:libVLCOptions
                                                          andDrawable:self];
        } else {
            _listPlayer = [[VLCMediaListPlayer alloc] initWithDrawable:self];
        }
        _mediaPlayer = _listPlayer.mediaPlayer;
        _listPlayerOptions = [libVLCOptions copy];
        [_mediaPlayer addObserver:self forKeyPath:@"time" options:0 context:nil];
#if !TARGET_OS_WATCH
        [self setupPlayerDialogProviderIfNeeded];
#endif
    } else {
        APLog(@"Reusing exising list player %@ with media player %@", _listPlayer, _mediaPlayer);
    }
    _listPlayer.delegate = self;

    VLCLibrary *library = _listPlayer.mediaPlayer.libraryInstance;
    [_httpAuthTokens enumerateKeysAndObjectsUsingBlock:^(NSURL *origin, NSString *token, BOOL *stop) {
        [library addHTTPAuthToken:token forOrigin:origin realm:nil scopes:nil];
    }];

    NSMutableArray *debugLoggers = [NSMutableArray array];
#if MEDIA_PLAYBACK_DEBUG
    VLCConsoleLogger *consoleLogger = [[VLCConsoleLogger alloc] init];
    consoleLogger.level = kVLCLogLevelDebug;
    [debugLoggers addObject:consoleLogger];
#endif
    BOOL saveDebugLogs = [userDefaults boolForKey:kVLCSaveDebugLogs];
    if (saveDebugLogs) {
        NSArray *searchPaths;
#if TARGET_OS_TV
        searchPaths = NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES);
#else
        searchPaths = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES);
#endif
        NSString* logFilePath = [searchPaths[0] stringByAppendingPathComponent:@"Logs"];
        NSFileManager *fileManager = [NSFileManager defaultManager];
        ret = [fileManager fileExistsAtPath:logFilePath];
        if (!ret) {
            [fileManager createDirectoryAtPath:logFilePath withIntermediateDirectories:YES attributes:nil error:nil];
        }
        NSDate *date = [NSDate date];
        NSDateFormatter *dateFormatter=[[NSDateFormatter alloc] init];
        [dateFormatter setTimeZone:[NSTimeZone timeZoneWithName:@"UTC"]];
        [dateFormatter setDateFormat:@"yyyy-MM-dd--HH-mm-ss"];
        logFilePath = [logFilePath stringByAppendingPathComponent:[NSString stringWithFormat: @"vlcdebug-%@.log", [dateFormatter stringFromDate:date]]];
        APLog(@"logging at '%@'", logFilePath);
        [fileManager createFileAtPath:logFilePath contents:nil attributes:nil];
        NSFileHandle *fileHandle = [NSFileHandle fileHandleForWritingAtPath:logFilePath];
        if (fileHandle) {
            VLCFileLogger *fileLogger = [[VLCFileLogger alloc] initWithFileHandle:fileHandle];
            fileLogger.level = kVLCLogLevelDebug;
            [debugLoggers addObject:fileLogger];
        }
    }
    [_listPlayer.mediaPlayer.libraryInstance setLoggers:debugLoggers];

#if !TARGET_OS_WATCH
    /// watchOS doesn't need an adjust filter since it doesn't support video playback.
    id<VLCFilter> newFilter = _listPlayer.mediaPlayer.adjustFilter;
    [newFilter applyParametersFrom:_adjustFilter.mediaPlayerAdjustFilter];
    newFilter.enabled = _adjustFilter.mediaPlayerAdjustFilter.isEnabled;
    _adjustFilter = [[VLCPlaybackServiceAdjustFilter alloc] initWithMediaPlayerAdjustFilter:newFilter];
#endif
#if TARGET_OS_IOS
    if (!_mediaController) {
        _mediaController = [[VLCPictureInPictureMediaController alloc] initWithMediaPlayer:_mediaPlayer];
    }
#endif

    [_mediaPlayer setDelegate:self];
    CGFloat defaultPlaybackSpeed = self.defaultPlaybackRate;
    if ([defaults boolForKey:kVLCSettingPlaybackSpeedAppliesToAll] && defaultPlaybackSpeed != 0.)
        [self setPlaybackRate:defaultPlaybackSpeed];
    else
        [self setPlaybackRate:1.0];
    int deinterlace = [[defaults objectForKey:kVLCSettingDeinterlace] intValue];
    [_mediaPlayer setDeinterlace:deinterlace withFilter:@"blend"];

    [_listPlayer setMediaList:self.mediaList];
    if ([defaults boolForKey:kVLCPlayerShouldRememberState]) {
        VLCRepeatMode repeatMode = [defaults integerForKey:kVLCPlayerIsRepeatEnabled];
        [_listPlayer setRepeatMode:repeatMode];
        _shuffleMode = [defaults boolForKey:kVLCPlayerIsShuffleEnabled];
    }

    BOOL equalizerEnabled = ![userDefaults boolForKey:kVLCSettingEqualizerProfileDisabled];
#if TARGET_OS_IOS || TARGET_OS_VISION
    BOOL customProfileEnabled = equalizerEnabled && [userDefaults boolForKey:kVLCCustomProfileEnabled];
#else
    BOOL customProfileEnabled = NO;
#endif

    VLCAudioEqualizer *equalizer;

    if (customProfileEnabled) {
        equalizer = [[VLCAudioEqualizer alloc] init];
    } else if (equalizerEnabled) {
        NSArray *presets = [VLCAudioEqualizer presets];
        NSInteger profile = [userDefaults integerForKey:kVLCSettingEqualizerProfile];
        if (presets.count == 0) {
            APLog(@"%s: no equalizer presets available, using default equalizer", __PRETTY_FUNCTION__);
            equalizer = [[VLCAudioEqualizer alloc] init];
        } else {
            if (profile < 0 || profile >= (NSInteger)presets.count) {
                APLog(@"%s: invalid equalizer preset index %ld (count=%lu), resetting to 0",
                      __PRETTY_FUNCTION__,
                      (long)profile,
                      (unsigned long)presets.count);
                profile = 0;
                [userDefaults setInteger:profile forKey:kVLCSettingEqualizerProfile];
            }
            equalizer = [[VLCAudioEqualizer alloc] initWithPreset:presets[(NSUInteger)profile]];
        }
    } else {
        float preampValue = [userDefaults floatForKey:kVLCSettingDefaultPreampLevel];
        if (preampValue != 0.) {
            equalizer = [[VLCAudioEqualizer alloc] init];
            equalizer.preAmplification = preampValue + kVLCEqualizerUnityPreamp;
        }
    }
    _mediaPlayer.equalizer = equalizer;
#if TARGET_OS_IOS || TARGET_OS_VISION
    if (customProfileEnabled) {
        [self applyCustomEqualizerProfileAtIndex:[userDefaults integerForKey:kVLCSettingEqualizerProfile]];
    }
#endif

#if TARGET_OS_IOS
    [_mediaPlayer setRendererItem:_renderer];
#endif

    /* we are playing a collection without a valid index,
     * so this is either 0 or totally random */
    if (_itemInMediaListToBePlayedFirst == -1) {
        int count = (int)_mediaList.count;
        if (_shuffleMode && count > 0) {
            _itemInMediaListToBePlayedFirst = arc4random_uniform(count - 1);
        } else {
            _itemInMediaListToBePlayedFirst = 0;
        }
    }

    if (_shuffleMode && _mediaList.count > 1) {
        _currentIndex = _itemInMediaListToBePlayedFirst;
        [self shuffleMediaList];
        _currentIndex = 0;
        _shuffledList = nil;
        [self rebuildShuffledListIfNeeded];
        _itemInMediaListToBePlayedFirst = 0;
    }

    VLCMediaList *initialMediaList = (_shuffleMode && _shuffledList.count > 0) ? _shuffledList : _mediaList;
    VLCMedia *media = [initialMediaList mediaAtIndex:_itemInMediaListToBePlayedFirst];
    media.delegate = self;
    // add options to the media
    if (self.mediaOptionsDictionary) {
        // if mediaOptionsDictionary is nil, it will not add any options.
        // this prevents the crash when the mediaOptionsDictionary is nil.
        [media addOptions:self.mediaOptionsDictionary];
    }

    if (_pathToExternalSubtitlesFile) {
        /* this could be a path or an absolute string - let's see */
        NSURL *subtitleURL = [NSURL URLWithString:_pathToExternalSubtitlesFile];
        if (!subtitleURL || !subtitleURL.scheme) {
            subtitleURL = [NSURL fileURLWithPath:_pathToExternalSubtitlesFile];
        }
        if (subtitleURL) {
            [media addOptions:@{ kVLCSettingSubtitlesFilePath : subtitleURL.absoluteString }];
        }
    }

    if ([self.delegate respondsToSelector:@selector(prepareForMediaPlayback:)])
        [self.delegate prepareForMediaPlayback:self];

    _currentAspectRatio = VLCAspectRatioDefault;
    _mediaPlayer.videoAspectRatio = NULL;
    _mediaPlayer.videoFitMode = VLCVideoFitSmaller;

    _playerIsSetup = YES;
    _consecutivePlaybackFailures = 0;

    [_playbackSessionManagementLock unlock];

    [[NSNotificationCenter defaultCenter] postNotificationName:VLCPlaybackServiceMediaListDidChange object:self];
    [self setNeedsMediaListSave];
}

- (void)_playNewMedia
{
    BOOL ret = [_playbackSessionManagementLock tryLock];
    if (!ret) {
        APLog(@"%s: locking failed", __PRETTY_FUNCTION__);
        return;
    }

    [_listPlayer playItemAtNumber:@(_itemInMediaListToBePlayedFirst)];
    _currentIndex = _itemInMediaListToBePlayedFirst;

    APLog(@"player is setup");
    [_playbackSessionManagementLock unlock];
}

- (void)stopPlayback
{
    [self _stopPlayback];
#if !TARGET_OS_WATCH
    [[NSFileManager defaultManager] removeItemAtURL:[self savedMediaListURL] error:nil];
#endif
}

- (void)_stopPlayback
{
    self.stopAfterCurrentItem = NO;

    BOOL ret = [_playbackSessionManagementLock tryLock];
    if (!ret) {
        APLog(@"%s: locking failed", __PRETTY_FUNCTION__);
        return;
    }

#if !TARGET_OS_TV
    // Last played VLCMLMedia before the playback stops
    VLCMLMedia *lastMedia = _currentlyPlayingLibraryMedia;
    if (lastMedia) {
        [[NSNotificationCenter defaultCenter] postNotificationName:VLCPlaybackServicePlaybackWillStop object: nil userInfo: @{VLCLastPlaylistPlayedMedia: lastMedia}];
    }
#endif

    _currentlyPlayingLibraryMedia = nil;
    _metadataMediaURL = nil;
    _needsInitialPlayback = NO;

    if (_playerIsSetup) {
        _isInFillToScreen = NO; // reset _isInFillToScreen after playback is finished

        if (_mediaPlayer) {
            if (_mediaPlayer.media) {
                if (_mediaPlayer.state != VLCMediaPlayerStateStopped) {
                    [_mediaPlayer pause];
                    [self savePlaybackState];
                    [_mediaPlayer stop];
                }
            }
        }

        if (_playbackCompletion) {
            BOOL finishedPlaybackWithError = false;
            if (_mediaPlayer.state == VLCMediaPlayerStateStopped && _mediaPlayer.media != nil) {
                // Since VLCMediaPlayerStateError is sometimes not matched with a valid media.
                // This checks for decoded Audio & Video blocks.
                VLCMediaStats stats = _mediaPlayer.media.statistics;
                finishedPlaybackWithError = (stats.decodedAudio == 0) && (stats.decodedVideo == 0);
            } else {
                finishedPlaybackWithError = _mediaPlayer.state == VLCMediaPlayerStateError;
            }
            finishedPlaybackWithError = finishedPlaybackWithError && !_sessionWillRestart;

            _playbackCompletion(!finishedPlaybackWithError);
        }
        _shuffledList = nil;

        if (!_sessionWillRestart) {
            _mediaList = nil;
            _mediaList = [[VLCMediaList alloc] init];
            _listPlayer.mediaList = _mediaList;
            [[NSNotificationCenter defaultCenter] postNotificationName:VLCPlaybackServiceMediaListDidChange object:self];

            for (NSURL *url in _openedLocalURLs) {
                [url stopAccessingSecurityScopedResource];
            }
            [_openedLocalURLs removeAllObjects];
        }
        _playerIsSetup = NO;
        APLog(@"Playback is stopped, session will restart %i", _sessionWillRestart);
    }
    [_playbackSessionManagementLock unlock];

    if (_sessionWillRestart) {
        dispatch_async(dispatch_get_main_queue(), ^{
            self->_sessionWillRestart = NO;
            [self startPlayback];
        });
    } else {
        [self cancelSleepTimer];
        NSDictionary *userInfo = @{VLCPlaybackServicePlaybackDidStopFailed: @(self->_lastPlaybackFailed)};
        self->_lastPlaybackFailed = NO;
        [[NSNotificationCenter defaultCenter] postNotificationName:VLCPlaybackServicePlaybackDidStop object:self userInfo:userInfo];
    }
}

- (void)restoreDelaysForMedia:(VLCMLMedia *)media
{
    BOOL saveAudioDelay = [[NSUserDefaults standardUserDefaults] boolForKey:kVLCSettingSaveAudioDelay];
    self.subtitleDelay = [media metadataOfType:VLCMLMetadataTypeSubtitleDelay].integer;
    self.audioDelay = saveAudioDelay ? [media metadataOfType:VLCMLMetadataTypeAudioDelay].integer : 0;
}

- (void)restoreAudioAndSubtitleTrack
{
    VLCMLMedia *media = [VLCMLMedia mediaForPlayingMedia:_mediaPlayer.media];

    if (![[NSUserDefaults standardUserDefaults] boolForKey:kVLCSettingPlaybackSpeedAppliesToAll]) {
        [self restorePlaybackRateForCurrentMedia];
    }

    if (media) {
        if (media.isNew) {
            [self disableSubtitlesIfNeeded];
            return;
        }

        BOOL disableSubtitles = [[NSUserDefaults standardUserDefaults] boolForKey:kVLCSettingDisableSubtitles];

        NSArray *audioTracks = _mediaPlayer.audioTracks;
        if (media.audioTrackIndex < audioTracks.count) {
            VLCMediaPlayerTrack *track = audioTracks[media.audioTrackIndex];
            track.selectedExclusively = YES;
        }

        if (disableSubtitles) {
            _primaryVideoSubtitleTrackId = nil;
            _secondaryVideoSubtitleTrackId = nil;
            [self syncVideoSubtitleState];
            return;
        } else {
            [_mediaPlayer deselectAllTextTracks];
            [self selectPrimaryVideoSubtitleAtIndex:media.primarySubtitleTrackIndex];
            [self selectSecondaryVideoSubtitleAtIndex:media.secondarySubtitleTrackIndex];
        }
    } else {
        [self disableSubtitlesIfNeeded];
    }
}

- (void)observeValueForKeyPath:(NSString *)keyPath ofObject:(id)object change:(NSDictionary *)change context:(void *)context
{
    dispatch_async(dispatch_get_main_queue(), ^{
        [self _restorePendingPlaybackPositionIfNeeded];

        if ([self.delegate respondsToSelector:@selector(playbackPositionUpdated:)]) {
            [self.delegate playbackPositionUpdated:self];
            if (self->_metadata.isLiveStream && [self mediaDuration] > 0) {
                [self setNeedsMetadataUpdate];
            }
        }

        if (self->_majorPositionChangeInProgress >= 1) {
            [self.metadata updateExposedTimingFromMediaPlayer:self->_listPlayer.mediaPlayer];
            self->_majorPositionChangeInProgress++;

            /* we wait up to 10 time change intervals for the major position change
             * to take effect, afterwards we give up, safe battery and let the OS calculate the position */
            if (self->_majorPositionChangeInProgress == 10) {
                self->_majorPositionChangeInProgress = 0;
            }
        }

        [[NSNotificationCenter defaultCenter] postNotificationName:VLCPlaybackServicePlaybackPositionUpdated
                                                            object:self];
    });
}

- (NSInteger)mediaDuration
{
    return _mediaPlayer.media.length.intValue;
}

- (VLCTime *)mediaLength
{
    return _mediaPlayer.media.length;
}

- (BOOL)isPlaying
{
    return _mediaPlayer.isPlaying;
}

- (VLCRepeatMode)repeatMode
{
    return _listPlayer.repeatMode;
}

- (void)setRepeatMode:(VLCRepeatMode)repeatMode
{
    _listPlayer.repeatMode = repeatMode;

    if ([self.delegate respondsToSelector:@selector(playModeUpdated)]) {
        [self.delegate playModeUpdated];
    }
    [[NSNotificationCenter defaultCenter] postNotificationName:VLCPlaybackServicePlaybackModeUpdated object:self];

    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    if ([defaults boolForKey:kVLCPlayerShouldRememberState]) {
        [defaults setInteger:repeatMode forKey:kVLCPlayerIsRepeatEnabled];
    }
}

- (BOOL)currentMediaHasChapters
{
    return [_mediaPlayer numberOfTitles] > 1 || [_mediaPlayer numberOfChaptersForTitle:_mediaPlayer.currentTitleIndex] > 1;
}

- (BOOL)currentMediaHasTrackToChooseFrom
{
    /* allow track selection if there is more than 1 audio track or if there is video because even if
     * there is only video, there will always be the option to download additional subtitles */
    return [[_mediaPlayer audioTracks] count] > 2 || [[_mediaPlayer videoTracks] count] >= 1;
}

- (BOOL)isSeekable
{
    return _mediaPlayer.isSeekable;
}

- (BOOL)isNextMediaAvailable
{
    if (_mediaList.count == 1) {
        return NO;
    }

    if (_currentIndex < _mediaList.count - 1) {
        return YES;
    }

    return NO;
}

- (NSNumber *)playbackTime
{
    return _mediaPlayer.time.value;
}

- (float)playbackRate
{
    return _mediaPlayer.rate;
}

- (void)setPlaybackRate:(float)playbackRate
{
    [_mediaPlayer setRate:playbackRate];
}

- (void)changePlaybackRateByFactor:(float)factor
{
    float rate = _mediaPlayer.rate * factor;
    self.playbackRate = MIN(MAX(rate, kVLCPlaybackRateMinimum), kVLCPlaybackRateMaximum);
}

- (float)restorePlaybackRateForCurrentMedia
{
    VLCMLMedia *media = [VLCMLMedia mediaForPlayingMedia:_mediaPlayer.media];
    float rate = [media metadataOfType:VLCMLMetadataTypeSpeed].integer / 100.0;
    if (rate <= 0.) {
        rate = 1.0;
    }
    [self setPlaybackRate:rate];
    return rate;
}

- (void)savePlaybackRateForCurrentMedia
{
    VLCMLMedia *media = [VLCMLMedia mediaForPlayingMedia:_mediaPlayer.media];
    [media setMetadataOfType:VLCMLMetadataTypeSpeed intValue:lroundf(_mediaPlayer.rate * 100.f)];
}

- (CGFloat)defaultPlaybackRate
{
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    id speedValue = [defaults objectForKey:kVLCSettingPlaybackSpeedDefaultValue];
    if ([speedValue isKindOfClass:[NSString class]] && [speedValue isEqualToString:@"custom"]) {
        return [defaults floatForKey:@"playback-speed-custom"];
    }
    return [speedValue floatValue];
}

- (void)setAudioDelay:(float)audioDelay
{
    _mediaPlayer.currentAudioPlaybackDelay = 1000.*audioDelay;
}

- (float)audioDelay
{
    return _mediaPlayer.currentAudioPlaybackDelay/1000.;
}

- (float)playbackPosition
{
    return [_mediaPlayer position];
}

- (void)setPlaybackPosition:(float)position
{
    if (isnan(position)) {
        return;
    }

    _mediaPlayer.position = MIN(MAX(position, .0f), 1.f);
    _majorPositionChangeInProgress = 1;
}

- (void)setABLoopFromPosition:(double)from toPosition:(double)to
{
    [_mediaPlayer setABLoopFromPosition:from toPosition:to];
}

- (void)resetABLoop
{
    [_mediaPlayer resetABLoop];
}

- (void)setSubtitleDelay:(float)subtitleDeleay
{
    _mediaPlayer.currentVideoSubTitleDelay = 1000.*subtitleDeleay;
}

- (float)subtitleDelay
{
    return _mediaPlayer.currentVideoSubTitleDelay/1000.;
}

- (void)toggleRepeatMode
{
    VLCRepeatMode newRepeatMode;
    if (_listPlayer.repeatMode == VLCRepeatAllItems) {
        newRepeatMode = VLCDoNotRepeat;
    } else {
        newRepeatMode = _listPlayer.repeatMode + 1;
    }

    [self setRepeatMode:newRepeatMode];
}

- (NSInteger)indexOfCurrentAudioTrack
{
    NSArray *audioTracks = [_mediaPlayer audioTracks];
    for (VLCMediaPlayerTrack *track in audioTracks) {
        if (track.isSelected) {
            return [audioTracks indexOfObject:track];
        }
    }
    return -1;
}

- (NSInteger)indexOfCurrentPrimaryVideoSubtitleTrack {
    return [self _indexOfTextTrackWithId:_primaryVideoSubtitleTrackId];
}

- (NSInteger)indexOfCurrentSecondaryVideoSubtitleTrack {
    return [self _indexOfTextTrackWithId:_secondaryVideoSubtitleTrackId];
}

- (NSInteger)_indexOfTextTrackWithId:(NSString *)trackId
{
    if (!trackId) {
        return -1;
    }

    NSArray<VLCMediaPlayerTrack *> *textTracks = [_mediaPlayer textTracks];
    NSInteger count = textTracks.count;
    for (NSInteger index = 0; index < count; index++) {
        if ([textTracks[index].trackId isEqualToString:trackId]) {
            return index;
        }
    }
    return -1;
}

- (VLCMediaPlayerChapterDescription *)currentChapterDescription
{
    return _mediaPlayer.currentChapterDescription;
}

- (NSInteger)indexOfCurrentChapter
{
    return _mediaPlayer.currentChapterIndex;
}

- (VLCMediaPlayerTitleDescription *)currentTitleDescription
{
    return _mediaPlayer.currentTitleDescription;
}

- (NSInteger)indexOfCurrentTitle
{
    return _mediaPlayer.currentTitleIndex;
}

- (NSInteger)numberOfVideoTracks
{
    return [[_mediaPlayer videoTracks] count];
}

- (NSInteger)numberOfAudioTracks
{
    return [[_mediaPlayer audioTracks] count] + 2;
}

- (NSInteger)numberOfVideoSubtitlesIndexes
{
    return [[_mediaPlayer textTracks] count] + 3;
}

- (NSArray<VLCMediaPlayerTrack *> *)audioTracks
{
    return [_mediaPlayer audioTracks];
}

- (NSArray<VLCMediaPlayerTrack *> *)textTracks
{
    return [_mediaPlayer textTracks];
}

- (NSInteger)numberOfTitles
{
    return  [_mediaPlayer numberOfTitles];
}

- (NSInteger)numberOfChaptersForCurrentTitle
{
    return [_mediaPlayer numberOfChaptersForTitle:_mediaPlayer.currentTitleIndex];
}

- (NSString *)videoSubtitleNameAtIndex:(NSInteger)index
{
    NSArray *textTracks = [_mediaPlayer textTracks];
    NSInteger count = textTracks.count;

    if (index == count) {
        return NSLocalizedString(@"LOAD_EXTERNAL", nil);
    } else if (index < count) {
        VLCMediaPlayerTrack *track = textTracks[index];
        return track.trackName;
    }
    return @"";
}

- (NSString *)audioTrackNameAtIndex:(NSInteger)index
{
    NSArray *audioTracks = _mediaPlayer.audioTracks;
    NSInteger count = audioTracks.count;

    if (index == count) {
        return NSLocalizedString(@"LOAD_EXTERNAL", nil);
    } else if (index < count) {
        VLCMediaPlayerTrack *track = audioTracks[index];
        return track.trackName;
    }
    return @"";
}

- (VLCMediaPlayerTitleDescription *)titleDescriptionAtIndex:(NSInteger)index
{
    if (index >= 0 && index < _mediaPlayer.titleDescriptions.count)
        return _mediaPlayer.titleDescriptions[index];
    return nil;
}

- (VLCMediaPlayerChapterDescription *)chapterDescriptionAtIndex:(NSInteger)index
{
    NSArray *chapterDescriptions = [_mediaPlayer chapterDescriptionsOfTitle:_mediaPlayer.currentTitleIndex];
    if (index >= 0 && index < chapterDescriptions.count)
        return chapterDescriptions[index];
    return nil;
}

- (void)selectAudioTrackAtIndex:(NSInteger)index
{
    [_mediaPlayer selectTrackAtIndex:index type:VLCMediaTrackTypeAudio];
}

- (void)disableAudio
{
    [_mediaPlayer deselectAllAudioTracks];
}

- (void)selectPrimaryVideoSubtitleAtIndex:(NSInteger)index {
    NSArray *textTracks = [_mediaPlayer textTracks];
    
    if (index >= 0 && index < textTracks.count) {
        VLCMediaPlayerTrack *track = textTracks[index];
        if ([_secondaryVideoSubtitleTrackId isEqualToString:track.trackId]) {
            _secondaryVideoSubtitleTrackId = nil;
        }

        _primaryVideoSubtitleTrackId = track.trackId;
        [self syncVideoSubtitleState];
    }
}

- (void)selectSecondaryVideoSubtitleAtIndex:(NSInteger)index {
    NSArray *textTracks = [_mediaPlayer textTracks];
    
    if (index >= 0 && index < textTracks.count) {
        VLCMediaPlayerTrack *track = textTracks[index];
        if ([_primaryVideoSubtitleTrackId isEqualToString:track.trackId]) {
            _primaryVideoSubtitleTrackId = nil;
        }
        _secondaryVideoSubtitleTrackId = track.trackId;
        [self syncVideoSubtitleState];
    }
}

- (void)syncVideoSubtitleState
{
    NSArray<VLCMediaPlayerTrack *> *textTracks = [_mediaPlayer textTracks];
    VLCMediaPlayerTrack *primaryTrack;
    VLCMediaPlayerTrack *secondaryTrack;

    for (VLCMediaPlayerTrack *track in textTracks) {
        if ([track.trackId isEqualToString:_primaryVideoSubtitleTrackId]) {
            primaryTrack = track;
        } else if ([track.trackId isEqualToString:_secondaryVideoSubtitleTrackId]) {
            secondaryTrack = track;
        }
    }

    NSMutableArray<VLCMediaPlayerTrack *> *tracksToSelect = [NSMutableArray array];
    if (primaryTrack) {
        [tracksToSelect addObject:primaryTrack];
    }
    if (secondaryTrack) {
        [tracksToSelect addObject:secondaryTrack];
    }

    [_mediaPlayer selectTextTracks:tracksToSelect];
}

- (void)disablePrimaryVideoSubtitle
{
    _primaryVideoSubtitleTrackId = nil;
    [self syncVideoSubtitleState];
}

- (void)disableSecondaryVideoSubtitle
{
    _secondaryVideoSubtitleTrackId = nil;
    [self syncVideoSubtitleState];
}

- (void)selectTitleAtIndex:(NSInteger)index
{
    if (index >= 0 && index < [_mediaPlayer numberOfTitles]) {
        //we can cast this cause we won't have more than 2 million titles
        _mediaPlayer.currentTitleIndex = (int)index;
    }
}

- (void)selectChapterAtIndex:(NSInteger)index
{
    if (index >= 0 && index < [self numberOfChaptersForCurrentTitle]) {
        //we can cast this cause we won't have more than 2 million chapters
        _mediaPlayer.currentChapterIndex = (int)index;
    }
}

- (void)shortJumpForward
{
    [_mediaPlayer shortJumpForward];
}

- (void)shortJumpBackward
{
    [_mediaPlayer shortJumpBackward];
}

- (VLCTime *)remainingTime
{
    return [_mediaPlayer remainingTime];
}

- (void)mediaPlayerStateChanged:(VLCMediaPlayerState)currentState
{
#if !TARGET_OS_WATCH
    if (currentState == VLCMediaPlayerStatePlaying ||
        currentState == VLCMediaPlayerStatePaused) {
        dispatch_async(dispatch_get_main_queue(), ^{
            [self->_pipController invalidatePlaybackState];
        });
    }
#endif

    VLCMedia *failedMedia = currentState == VLCMediaPlayerStateError ? _mediaPlayer.media : nil;

    dispatch_async(dispatch_get_main_queue(), ^{
        switch (currentState) {
            case VLCMediaPlayerStateOpening: {
                APLog(@"%s: opening", __func__);
                self->_needsInitialPlayback = NO;
                self->_openedMedia = self->_mediaPlayer.media;
                self->_pendingSubtitleSlaveSelection = NO;

                /* attach delegate */
                self->_mediaPlayer.media.delegate = self;

                /* on-the-fly values through hidden API */
                NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
#pragma clang diagnostic push
#pragma clang diagnostic ignored "-Wundeclared-selector"
                [self->_mediaPlayer performSelector:@selector(setTextRendererFont:) withObject:[defaults objectForKey:kVLCSettingSubtitlesFont]];
                [self->_mediaPlayer performSelector:@selector(setTextRendererFontSize:) withObject:[defaults objectForKey:kVLCSettingSubtitlesFontSize]];
                [self->_mediaPlayer performSelector:@selector(setTextRendererFontColor:) withObject:[defaults objectForKey:kVLCSettingSubtitlesFontColor]];
                [self->_mediaPlayer performSelector:@selector(setTextRendererFontForceBold:) withObject:[defaults objectForKey:kVLCSettingSubtitlesBoldFont]];
#pragma clang diagnostic pop

                if (![self _applyStartPositionIfNeeded]) {
#if !TARGET_OS_TV
                    [self _recoverLastPlaybackState];
#endif
                }
                [self restoreDelaysForMedia:[VLCMLMedia mediaForPlayingMedia:self->_mediaPlayer.media]];
                [self setNeedsMetadataUpdate];
#if !TARGET_OS_WATCH
                [self saveCurrentlyPlayingMediaIdentifier];
#endif
                [[NSNotificationCenter defaultCenter] postNotificationName:VLCPlaybackServicePlaybackDidStart object:self userInfo:@{
                    kVLCPlayerOpenInMiniPlayer: @(self->_openInMiniPlayer),
                    kVLCPlayerExpectsAudioOnlyContent: @(self.expectsAudioOnlyContent)
                }];
                self->_openInMiniPlayer = NO;
                self.expectsAudioOnlyContent = NO;
            } break;

            case VLCMediaPlayerStatePlaying: {
                APLog(@"%s: playing", __func__);
                [[NSNotificationCenter defaultCenter] postNotificationName:VLCPlaybackServicePlaybackDidResume object:self];
#if TARGET_OS_IOS
                [self saveMediaForWidget];
#endif
            } break;

            case VLCMediaPlayerStatePaused: {
                APLog(@"%s: paused", __func__);
                [self savePlaybackState];
                [[NSNotificationCenter defaultCenter] postNotificationName:VLCPlaybackServicePlaybackDidPause object:self];
            } break;

            case VLCMediaPlayerStateError: {
                APLog(@"%s: playback failed", __func__);
                self->_consecutivePlaybackFailures++;
                if ([self _canMoveOnAfterFailureOfMedia:failedMedia]) {
                    break;
                }
                self->_lastPlaybackFailed = YES;
                dispatch_async(dispatch_get_main_queue(),^{
                    [[NSNotificationCenter defaultCenter] postNotificationName:VLCPlaybackServicePlaybackDidFail object:self];
                });
                self->_sessionWillRestart = NO;
                [self _stopPlayback];
            } break;
            case VLCMediaPlayerStateStopping: {
                APLog(@"%s: stopping", __func__);
                [self savePlaybackState];
            } break;
            case VLCMediaPlayerStateStopped: {
                APLog(@"%s: stopped", __func__);
                [self->_listPlayer.mediaList lock];
                NSUInteger listCount = self->_listPlayer.mediaList.count;
                [self->_listPlayer.mediaList unlock];

                if ([self->_listPlayer.mediaList indexOfMedia:self->_mediaPlayer.media] == listCount - 1
                    && self.repeatMode == VLCDoNotRepeat) {
                    self->_sessionWillRestart = NO;
                    [self _stopPlayback];
                }
            } break;
            default:
                APLog(@"%s: unknown state", __func__);
                break;
        }

        [self _restorePendingPlaybackPositionIfNeeded];

        self->_mediaPlayerState = currentState;

        if ([self.delegate respondsToSelector:@selector(mediaPlayerStateChanged:isPlaying:currentMediaHasTrackToChooseFrom:currentMediaHasChapters:forPlaybackService:)]) {
            [self.delegate mediaPlayerStateChanged:currentState
                                         isPlaying:self->_mediaPlayer.isPlaying
                  currentMediaHasTrackToChooseFrom:self.currentMediaHasTrackToChooseFrom
                           currentMediaHasChapters:self.currentMediaHasChapters
                                forPlaybackService:self];
        }

        [self setNeedsPlaybackStateUpdate];
    });
}

- (BOOL)_canMoveOnAfterFailureOfMedia:(VLCMedia *)media
{
    if (self.repeatMode == VLCRepeatCurrentItem) {
        return NO;
    }

    VLCMediaList *mediaList = _listPlayer.mediaList;
    NSUInteger count = mediaList.count;
    NSUInteger index = [mediaList indexOfMedia:media];
    if (index == NSNotFound || _consecutivePlaybackFailures >= count) {
        return NO;
    }

    return self.repeatMode == VLCRepeatAllItems || index < count - 1;
}

- (void)mediaPlayerBufferingChanged:(float)progress
{
    dispatch_async(dispatch_get_main_queue(), ^{
        if ([self.delegate respondsToSelector:@selector(mediaPlayerBufferingChanged:forPlaybackService:)]) {
            [self.delegate mediaPlayerBufferingChanged:progress forPlaybackService:self];
        }
    });
}

- (void)mediaPlayerRateChanged:(float)rate
{
    dispatch_async(dispatch_get_main_queue(), ^{
        [self->_metadata updatePlaybackStateFromMediaPlayer:self->_mediaPlayer];
        [[NSNotificationCenter defaultCenter] postNotificationName:VLCPlaybackServicePlaybackRateDidChange object:self];
    });
}

- (void)mediaPlayerCorkChanged:(BOOL)corked
{
    dispatch_async(dispatch_get_main_queue(), ^{
        if (corked) {
            if (self->_mediaPlayer.isPlaying) {
                self->_pausedOnCork = YES;
                [self->_mediaPlayer pause];
                [self savePlaybackState];
            }
        } else if (self->_pausedOnCork) {
            self->_pausedOnCork = NO;
            [self->_mediaPlayer play];
        }
    });
}

- (void)mediaPlayerTrackAdded:(NSString *)trackId withType:(VLCMediaTrackType)trackType
{
    dispatch_async(dispatch_get_main_queue(), ^{
        self->_consecutivePlaybackFailures = 0;

        if ([self.delegate respondsToSelector:@selector(mediaPlayerTrackAdded:forPlaybackService:)]) {
            [self.delegate mediaPlayerTrackAdded:trackType forPlaybackService:self];
        }

        if (trackType != VLCMediaTrackTypeText || !self->_pendingSubtitleSlaveSelection) {
            return;
        }

        self->_pendingSubtitleSlaveSelection = NO;
        [self selectPrimaryVideoSubtitleAtIndex:[self _indexOfTextTrackWithId:trackId]];
        [[NSNotificationCenter defaultCenter] postNotificationName:VLCPlaybackServicePlaybackMetadataDidChange object:nil];
    });
}

- (void)mediaPlayerTrackSelected:(VLCMediaTrackType)trackType selectedId:(NSString *)selectedId unselectedId:(NSString *)unselectedId
{
    if (trackType != VLCMediaTrackTypeText) {
        return;
    }

    dispatch_async(dispatch_get_main_queue(), ^{
        BOOL selectionChanged = NO;

        if ([unselectedId isEqualToString:self->_primaryVideoSubtitleTrackId]) {
            self->_primaryVideoSubtitleTrackId = nil;
            selectionChanged = YES;
        } else if ([unselectedId isEqualToString:self->_secondaryVideoSubtitleTrackId]) {
            self->_secondaryVideoSubtitleTrackId = nil;
            selectionChanged = YES;
        }

        if (selectedId
            && ![selectedId isEqualToString:self->_primaryVideoSubtitleTrackId]
            && ![selectedId isEqualToString:self->_secondaryVideoSubtitleTrackId]) {
            if (!self->_primaryVideoSubtitleTrackId) {
                self->_primaryVideoSubtitleTrackId = selectedId;
                selectionChanged = YES;
            } else if (!self->_secondaryVideoSubtitleTrackId) {
                self->_secondaryVideoSubtitleTrackId = selectedId;
                selectionChanged = YES;
            }
        }

        if (selectionChanged) {
            [[NSNotificationCenter defaultCenter] postNotificationName:VLCPlaybackServicePlaybackMetadataDidChange object:nil];
        }
    });
}

#pragma mark - playback controls
- (void)playPause
{
    [_mediaPlayer isPlaying] ? [self pause] : [self play];
}

- (void)play
{
    if (_needsInitialPlayback) {
        [_listPlayer playMedia:_mediaPlayer.media];
        return;
    }
    [_listPlayer play];
}

- (void)pause
{
    [_listPlayer pause];
}

- (void)playItemAtIndex:(NSUInteger)index
{
    self.stopAfterCurrentItem = NO;
    VLCMediaList *mediaList = _shuffleMode ? _shuffledList : _mediaList;
    VLCMedia *media = [mediaList mediaAtIndex:index];
    [_listPlayer playItemAtNumber:[NSNumber numberWithUnsignedInteger:index]];
    _mediaPlayer.media = media;
    _currentIndex = [mediaList indexOfMedia:media];

    if ([self.delegate respondsToSelector:@selector(prepareForMediaPlayback:)])
        [self.delegate prepareForMediaPlayback:self];
}

- (NSUInteger)appendMedia:(VLCMedia *)media
{
    NSAssert(NSThread.isMainThread, @"Queue changes must run on the main thread");
    if (!_mediaList)
        _mediaList = [[VLCMediaList alloc] init];
    if (_shuffleMode && _mediaList.count == 0)
        _shuffledList = nil;
    [self rebuildShuffledListIfEmpty];

    [_mediaList lock];
    NSUInteger index = [_mediaList addMedia:media];
    [_mediaList unlock];
    if (_shuffleMode) {
        [_shuffledList lock];
        [_shuffledList addMedia:media];
        [_shuffledList unlock];
        @synchronized (_shuffledOrder) {
            [_shuffledOrder addObject:@(index)];
        }
    }

    [self setNeedsMediaListSave];
    [[NSNotificationCenter defaultCenter] postNotificationName:VLCPlaybackServiceMediaListDidChange object:self];
    if ([self.delegate respondsToSelector:@selector(reloadPlayQueue)])
        [self.delegate reloadPlayQueue];
    return index;
}

- (void)rebuildShuffledListIfEmpty
{
    if (!_shuffleMode || _shuffledList.count > 0)
        return;

    [self shuffleMediaList];
    _currentIndex = 0;
    [self rebuildShuffledListIfNeeded];
}

- (NSString *)queueTitleForMedia:(VLCMedia *)media libraryMedia:(VLCMLMedia *)libraryMedia libraryTitle:(NSString *)libraryTitle
{
    BOOL isLibraryMedia = libraryMedia && (!libraryMedia.isExternalMedia || libraryMedia.nbSubscriptions > 0);
    if (isLibraryMedia && libraryTitle.length > 0)
        return libraryTitle;
    return media.metaData.title ?: @"";
}

- (NSString *)queueDurationForMedia:(VLCMedia *)media libraryMedia:(VLCMLMedia *)libraryMedia
{
    NSNumber *duration = media.length.value;
    if (!duration)
        duration = @(libraryMedia.duration);
    return duration.longLongValue > 0 ? [VLCTime timeWithNumber:duration].stringValue : @"";
}

- (void)setShuffleMode:(BOOL)shuffleMode
{
    _shuffleMode = shuffleMode;

    if (_shuffleMode) {
        [self shuffleMediaList];
        _currentIndex = 0;
        [self rebuildShuffledListIfNeeded];
    } else {
        _currentIndex = [_mediaList indexOfMedia:self.currentlyPlayingMedia];
        _shuffledList = nil;
        _listPlayer.mediaList = _mediaList;
    }

    if ([self.delegate respondsToSelector:@selector(playModeUpdated)]) {
        [self.delegate playModeUpdated];
    }

    [[NSNotificationCenter defaultCenter] postNotificationName:VLCPlaybackServiceShuffleModeUpdated object:self];

    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    if ([[defaults valueForKey:kVLCPlayerShouldRememberState] boolValue]) {
        [defaults setBool:shuffleMode forKey:kVLCPlayerIsShuffleEnabled];
    }
}

- (void)shuffleMediaList {
    @synchronized (_shuffledOrder) {
        NSInteger mediaListLength = _mediaList.count;

        [_shuffledOrder removeAllObjects];

        for (int i = 0; i < mediaListLength; i++)
        {
            [_shuffledOrder addObject:[NSNumber numberWithInt:i]];
        }
        if (mediaListLength <= 1)
            return;

        if (_currentIndex > 0 && _currentIndex < mediaListLength) {
            [_shuffledOrder exchangeObjectAtIndex:0 withObjectAtIndex:_currentIndex];
        }
        for (NSInteger i = 1; i < mediaListLength; i++) {
            NSInteger nElements = mediaListLength - i;
            NSInteger n = arc4random_uniform((uint32_t)nElements) + i;
            [_shuffledOrder exchangeObjectAtIndex:i withObjectAtIndex:n];
        }
    }
}

- (void)rebuildShuffledListIfNeeded
{
    @synchronized (_shuffledOrder) {
        if ([_shuffledList count] != 0) {
            return;
        }

        NSMutableArray<VLCMedia *> *shuffledMedias = [[NSMutableArray alloc] init];
        NSUInteger mediaListCount = _mediaList.count;
        NSUInteger shuffledOrderCount = _shuffledOrder.count;
        for (NSInteger i = _currentIndex; i < mediaListCount; i++) {
            if (i < shuffledOrderCount) {
                NSUInteger shuffleOrderIndex = [_shuffledOrder[i] unsignedIntegerValue];
                if (shuffleOrderIndex < mediaListCount) {
                    [shuffledMedias addObject:[_mediaList mediaAtIndex:shuffleOrderIndex]];
                }
            }
        }

        _shuffledList = [[VLCMediaList alloc] initWithArray:shuffledMedias];
        _listPlayer.mediaList = _shuffledList;
    }
}

- (NSInteger)nextMediaIndex:(BOOL)isButtonPressed
{
    VLCMediaList *currentMediaList = _shuffleMode ? _shuffledList : _mediaList;
    int mediaListCount = (int) currentMediaList.count;

    NSInteger nextIndex = 0;
    if (!_currentIndex) {
        NSUInteger playingIndex = [currentMediaList indexOfMedia:self.currentlyPlayingMedia];
        if (playingIndex != NSNotFound)
            _currentIndex = playingIndex;
    }

    if (self.repeatMode == VLCRepeatCurrentItem && !isButtonPressed) {
        return _currentIndex;
    }

    // Normal playback
    if (_currentIndex + 1 < mediaListCount) {
        nextIndex = _currentIndex + 1;
    } else {
        if (self.repeatMode == VLCRepeatAllItems) {
            nextIndex = 0;
        } else {
            nextIndex = -1;
        }
    }

    _currentIndex = nextIndex;

    return _currentIndex;
}

- (BOOL)next
{
    if (_mediaList.count == 1) {
        NSNumber *skipLength = [[NSUserDefaults standardUserDefaults] valueForKey:kVLCSettingPlaybackForwardSkipLength];
        [_mediaPlayer jumpForward:skipLength.intValue];
        return YES;
    }

    self.stopAfterCurrentItem = NO;
    NSInteger nextIndex = [self nextMediaIndex:true];

    if (nextIndex < 0) {
        if (self.repeatMode == VLCRepeatAllItems) {
            [self savePlaybackState];
            [_listPlayer next];
            [[NSNotificationCenter defaultCenter]
             postNotificationName:VLCPlaybackServicePlaybackMetadataDidChange object:self];
        } else if (self.repeatMode == VLCDoNotRepeat) {
            [self _stopPlayback];
        }
        return NO;
    }
    [self savePlaybackState];

    [_listPlayer playItemAtNumber:@(nextIndex)];
    [[NSNotificationCenter defaultCenter] postNotificationName:VLCPlaybackServicePlaybackMetadataDidChange object:self];
    return YES;
}

- (BOOL)previous
{
    if (_mediaList.count > 1) {
        VLCTime *playedTime = self.playedTime;
        if (playedTime.value.longLongValue / 2000 >= 1) {
            self.playbackPosition = .0;
        } else {
            self.stopAfterCurrentItem = NO;
            [self savePlaybackState];

            if (!_currentIndex) {
                VLCMediaList *currentMediaList = _shuffleMode ? _shuffledList : _mediaList;
                NSUInteger playingIndex = [currentMediaList indexOfMedia:self.currentlyPlayingMedia];
                if (playingIndex != NSNotFound)
                    _currentIndex = playingIndex;
            }

            if (_currentIndex > 0) {
                _currentIndex -= 1;
            } else if (_listPlayer.repeatMode == VLCRepeatAllItems) {
                _currentIndex = _mediaList.count - 1;
            }

            [_listPlayer playItemAtNumber:@(_currentIndex)];
        }
    } else {
        NSNumber *skipLength = [[NSUserDefaults standardUserDefaults] valueForKey:kVLCSettingPlaybackBackwardSkipLength];
        [_mediaPlayer jumpBackward:skipLength.intValue];
    }
    return YES;
}

- (void)jumpForward:(int)interval
{
    [_mediaPlayer jumpForward:interval];
}

- (void)jumpBackward:(int)interval
{
    [_mediaPlayer jumpBackward:interval];
}

- (void)nextFrame
{
    [_mediaPlayer gotoNextFrame];
}

- (void)previousFrame
{
    [_mediaPlayer gotoPreviousFrame];
}

- (void)switchToFillToScreen
{
    _mediaPlayer.videoFitMode = VLCVideoFitLarger;
    _isInFillToScreen = YES;
}

- (void)switchAspectRatio:(BOOL)toggleFullScreen
{
    if (toggleFullScreen) {
        // Set previousAspectRatio to current, unless we're in full screen
        _previousAspectRatio = _isInFillToScreen ? _previousAspectRatio : _currentAspectRatio;
        _currentAspectRatio = _isInFillToScreen ? _previousAspectRatio : VLCAspectRatioFillToScreen;
    } else {
        // Increment unless hitting last aspectratio
        _currentAspectRatio = _currentAspectRatio == VLCAspectRatioThirtyNineToOne ? VLCAspectRatioDefault : _currentAspectRatio + 1;
    }

    // If fullScreen is toggled directly and then the aspect ratio changes, fullScreen is not reset
    if (_isInFillToScreen) _isInFillToScreen = NO;

    [self applyAspectRatio];

    if ([self.delegate respondsToSelector:@selector(showStatusMessage:)]) {
        [self.delegate showStatusMessage:[NSString stringWithFormat:NSLocalizedString(@"AR_CHANGED", nil), [VLCAspectRatioBridge stringToDisplayFor:_currentAspectRatio]]];
    }
}

- (void)setCurrentAspectRatio:(NSInteger)currentAspectRatio
{
    _currentAspectRatio = currentAspectRatio;
    [self applyAspectRatio];
}

- (void)applyAspectRatio
{
    switch (_currentAspectRatio) {
        case VLCAspectRatioDefault:
            _mediaPlayer.videoFitMode = VLCVideoFitSmaller;
            _mediaPlayer.videoAspectRatio = NULL;
            break;
        case VLCAspectRatioFillToScreen:
            // Reset aspect ratio only with aspectRatio button since we want to keep
            // the user ratio with double tap.
            _mediaPlayer.videoAspectRatio = NULL;
            [self switchToFillToScreen];
            break;
        case VLCAspectRatioFourToThree:
        case VLCAspectRatioFiveToFour:
        case VLCAspectRatioSixteenToTen:
        case VLCAspectRatioSixteenToNine:
        case VLCAspectRatioTwentyOneToOne:
        case VLCAspectRatioThirtyFiveToOne:
        case VLCAspectRatioThirtyNineToOne:
            _mediaPlayer.videoFitMode = VLCVideoFitSmaller;
            NSString *aspectRatio = [VLCAspectRatioBridge valueFor:_currentAspectRatio];
            _mediaPlayer.videoAspectRatio = aspectRatio;
    }

    if ([self.delegate respondsToSelector:@selector(playbackServiceDidSwitchAspectRatio:)]) {
        [_delegate playbackServiceDidSwitchAspectRatio:_currentAspectRatio];
    }
}

#if !TARGET_OS_WATCH
- (void)setVideoOutputView:(UIView *)videoOutputView
{
    dispatch_async(dispatch_get_main_queue(), ^{
        if (videoOutputView) {
            if ([self->_actualVideoOutputView superview] != nil)
                [self->_actualVideoOutputView removeFromSuperview];

            self->_actualVideoOutputView.frame = (CGRect){CGPointZero, videoOutputView.frame.size};

            [videoOutputView addSubview:self->_actualVideoOutputView];
            [self->_actualVideoOutputView layoutSubviews];
            [self->_actualVideoOutputView updateConstraints];
            [self->_actualVideoOutputView setNeedsLayout];
        } else
            [self->_actualVideoOutputView removeFromSuperview];

        self->_videoOutputViewWrapper = videoOutputView;
    });
}

- (UIView *)videoOutputView
{
    return _videoOutputViewWrapper;
}

#endif

#pragma mark - 360 Support

- (BOOL)updateViewpoint:(CGFloat)yaw pitch:(CGFloat)pitch roll:(CGFloat)roll fov:(CGFloat)fov absolute:(BOOL)absolute
{
    //adjusting the values
    if (fabs(yaw) > 180) {
        yaw = yaw > 0 ? yaw - 360 : yaw + 360;
    }
    if (fabs(roll) > 180) {
        roll = roll > 0 ? roll - 360 : roll + 360;
    }
    if (fabs(pitch) > 90) {
        pitch = pitch > 0 ? pitch - 180 : pitch + 180;
    }
    return [_mediaPlayer updateViewpoint:yaw pitch:pitch roll:roll fov:fov absolute:absolute];
}

- (CGFloat)yaw
{
    return _mediaPlayer.yaw;
}

- (CGFloat)pitch
{
    return _mediaPlayer.pitch;
}

- (CGFloat)roll
{
    return _mediaPlayer.roll;
}

- (CGFloat)fov
{
    return _mediaPlayer.fov;
}

- (BOOL)currentMediaIs360Video
{
    return [self currentMediaProjection] == VLCMediaProjectionEquiRectangular;
}

- (NSInteger)currentMediaProjection
{
    NSArray *videoTracks = _mediaPlayer.videoTracks;
    VLCMediaPlayerTrack *selectedVideoTrack = nil;
    for (VLCMediaPlayerTrack *track in videoTracks) {
        if (track.selected) {
            selectedVideoTrack = track;
            break;
        }
    }
    if (selectedVideoTrack) {
        return selectedVideoTrack.video.projection;
    }
    return -1;
}

#pragma mark - equalizer

- (void)setAmplification:(CGFloat)amplification forBand:(unsigned int)index
{
    VLCAudioEqualizer *equalizer = _mediaPlayer.equalizer;
    if (!equalizer) {
        equalizer = [[VLCAudioEqualizer alloc] init];
        equalizer.preAmplification = self.preAmplification + kVLCEqualizerUnityPreamp;
        _mediaPlayer.equalizer = equalizer;
    }

    NSArray *bands = equalizer.bands;
    if (index < bands.count) {
        VLCAudioEqualizerBand *band = equalizer.bands[index];
        band.amplification = amplification;
    }
}

- (CGFloat)amplificationOfBand:(unsigned int)index
{
    NSArray<VLCAudioEqualizerBand *> *bands = _mediaPlayer.equalizer.bands;
    if (index < bands.count) {
        return bands[index].amplification;
    }
    return 0.;
}

- (NSArray<VLCAudioEqualizerPreset *> *)equalizerProfiles
{
    return VLCAudioEqualizer.presets;
}

- (void)resetEqualizerFromProfile:(unsigned int)profile
{
    NSUserDefaults *userDefaults = [NSUserDefaults standardUserDefaults];
    if (profile == 0) {
        _mediaPlayer.equalizer = nil;
        [userDefaults setBool:YES forKey:kVLCSettingEqualizerProfileDisabled];

        float preampValue = [userDefaults floatForKey:kVLCSettingDefaultPreampLevel];
        if (preampValue != 0.) {
            APLog(@"Enforcing presumbly disabled equalizer due to custom preamp value of %f2.0", preampValue);
            VLCAudioEqualizer *eq = [[VLCAudioEqualizer alloc] init];
            eq.preAmplification = preampValue + kVLCEqualizerUnityPreamp;
            _mediaPlayer.equalizer = eq;
        }
        return;
    }

    [userDefaults setBool:NO forKey:kVLCSettingEqualizerProfileDisabled];

    unsigned int actualProfile = profile - 1;
    NSArray *presets = [VLCAudioEqualizer presets];
    if (presets.count == 0) {
        APLog(@"%s: no equalizer presets available, using default equalizer", __PRETTY_FUNCTION__);
        _mediaPlayer.equalizer = [[VLCAudioEqualizer alloc] init];
        [userDefaults setInteger:0 forKey:kVLCSettingEqualizerProfile];
        return;
    }
    if (actualProfile >= presets.count) {
        APLog(@"%s: invalid equalizer preset index %u (count=%lu), resetting to 0",
              __PRETTY_FUNCTION__,
              actualProfile,
              (unsigned long)presets.count);
        actualProfile = 0;
    }
    [userDefaults setInteger:actualProfile forKey:kVLCSettingEqualizerProfile];
    VLCAudioEqualizer *equalizer = [[VLCAudioEqualizer alloc] initWithPreset:presets[actualProfile]];
    _mediaPlayer.equalizer = equalizer;
}

- (void)setPreAmplification:(CGFloat)preAmplification
{
    VLCAudioEqualizer *equalizer = _mediaPlayer.equalizer;
    if (equalizer) {
        equalizer.preAmplification = preAmplification + kVLCEqualizerUnityPreamp;
        return;
    }

    equalizer = [[VLCAudioEqualizer alloc] init];
    equalizer.preAmplification = preAmplification + kVLCEqualizerUnityPreamp;
    _mediaPlayer.equalizer = equalizer;
}

- (CGFloat)preAmplification
{
    VLCAudioEqualizer *equalizer = _mediaPlayer.equalizer;
    if (equalizer) {
        return equalizer.preAmplification - kVLCEqualizerUnityPreamp;
    }

    return [[NSUserDefaults standardUserDefaults] floatForKey:kVLCSettingDefaultPreampLevel];
}

- (unsigned int)numberOfBands
{
    /* we need to alloc an equalizer here to get the number of bands to have a proper UI
     * in case no equalizer was configured yet */
    VLCAudioEqualizer *equalizer = _mediaPlayer.equalizer;
    if (!equalizer) {
        equalizer = [[VLCAudioEqualizer alloc] init];
    }
    return (unsigned int)equalizer.bands.count;
}

- (CGFloat)frequencyOfBandAtIndex:(unsigned int)index
{
    VLCAudioEqualizer *equalizer = _mediaPlayer.equalizer;
    if (!equalizer) {
        equalizer = [[VLCAudioEqualizer alloc] init];
    }
    VLCAudioEqualizerBand *band = equalizer.bands[index];
    return band.frequency;
}

#if TARGET_OS_IOS || TARGET_OS_VISION
- (NSIndexPath *)selectedEqualizerProfile
{
    /* this is a bit complex, if the eq is off, we need to return 0
     * if it is on, we need to provide the profile + 1 as the UI fakes a "Off" profile in its list */
    NSUserDefaults *userDefaults = [NSUserDefaults standardUserDefaults];
    if ([userDefaults boolForKey:kVLCSettingEqualizerProfileDisabled]) {
        return [NSIndexPath indexPathForRow:0 inSection:0];
    }

    unsigned int actualProfile = (unsigned int)[userDefaults integerForKey:kVLCSettingEqualizerProfile];
    if (![userDefaults boolForKey:kVLCCustomProfileEnabled]) {
        return [NSIndexPath indexPathForRow:actualProfile + 1 inSection:0];
    } else {
        return [NSIndexPath indexPathForRow:actualProfile inSection:1];
    }
}

- (nullable CustomEqualizerProfiles *)storedCustomEqualizerProfiles
{
    NSData *encodedProfiles = [[NSUserDefaults standardUserDefaults] dataForKey:kVLCCustomEqualizerProfiles];
    if (!encodedProfiles) {
        return nil;
    }
    return [CustomEqualizerProfiles unarchiveFrom:encodedProfiles];
}

- (void)storeCustomEqualizerProfiles:(CustomEqualizerProfiles *)customProfiles
{
    NSData *encodedProfiles = [NSKeyedArchiver archivedDataWithRootObject:customProfiles requiringSecureCoding:NO error:nil];
    [[NSUserDefaults standardUserDefaults] setObject:encodedProfiles forKey:kVLCCustomEqualizerProfiles];
}

- (NSArray<NSString *> *)customEqualizerProfileNames
{
    return [[self storedCustomEqualizerProfiles].profiles valueForKey:@"name"] ?: @[];
}

- (void)applyEqualizerPreset:(unsigned int)profile
{
    [[NSUserDefaults standardUserDefaults] setBool:NO forKey:kVLCCustomProfileEnabled];
    [self resetEqualizerFromProfile:profile];
}

- (void)applyCustomEqualizerProfileAtIndex:(NSUInteger)index
{
    NSArray<CustomEqualizerProfile *> *profiles = [self storedCustomEqualizerProfiles].profiles;
    if (index >= profiles.count) {
        return;
    }

    CustomEqualizerProfile *selectedProfile = profiles[index];
    self.preAmplification = selectedProfile.preAmpLevel - kVLCEqualizerUnityPreamp;
    NSArray<NSNumber *> *frequencies = selectedProfile.frequencies;
    NSUInteger bandCount = frequencies.count;
    for (NSUInteger bandIndex = 0; bandIndex < bandCount; bandIndex++) {
        [self setAmplification:frequencies[bandIndex].floatValue forBand:(unsigned int)bandIndex];
    }

    [self selectCustomEqualizerProfileAtIndex:index];
}

- (void)selectCustomEqualizerProfileAtIndex:(NSUInteger)index
{
    NSUserDefaults *userDefaults = [NSUserDefaults standardUserDefaults];
    [userDefaults setInteger:index forKey:kVLCSettingEqualizerProfile];
    [userDefaults setBool:NO forKey:kVLCSettingEqualizerProfileDisabled];
    [userDefaults setBool:YES forKey:kVLCCustomProfileEnabled];
}

- (void)restoreSavedEqualizerProfile
{
    NSUserDefaults *userDefaults = [NSUserDefaults standardUserDefaults];
    if ([userDefaults boolForKey:kVLCCustomProfileEnabled]) {
        [self applyCustomEqualizerProfileAtIndex:[userDefaults integerForKey:kVLCSettingEqualizerProfile]];
    } else if ([userDefaults boolForKey:kVLCSettingEqualizerProfileDisabled]) {
        [self resetEqualizerFromProfile:0];
    } else {
        [self resetEqualizerFromProfile:(unsigned int)[userDefaults integerForKey:kVLCSettingEqualizerProfile] + 1];
    }
}

- (void)saveCustomEqualizerProfileWithName:(NSString *)name
{
    unsigned int bandCount = [self numberOfBands];
    NSMutableArray<NSNumber *> *frequencies = [NSMutableArray arrayWithCapacity:bandCount];
    for (unsigned int bandIndex = 0; bandIndex < bandCount; bandIndex++) {
        [frequencies addObject:@((float)[self amplificationOfBand:bandIndex])];
    }

    CustomEqualizerProfile *profile = [[CustomEqualizerProfile alloc] initWithName:name
                                                                       preAmpLevel:(float)self.preAmplification + kVLCEqualizerUnityPreamp
                                                                       frequencies:frequencies];
    CustomEqualizerProfiles *customProfiles = [self storedCustomEqualizerProfiles];
    if (customProfiles) {
        customProfiles.profiles = [customProfiles.profiles arrayByAddingObject:profile];
    } else {
        customProfiles = [[CustomEqualizerProfiles alloc] initWithProfiles:@[profile]];
    }
    [self storeCustomEqualizerProfiles:customProfiles];
    [self selectCustomEqualizerProfileAtIndex:customProfiles.profiles.count - 1];
}

- (void)renameCustomEqualizerProfileAtIndex:(NSUInteger)index toName:(NSString *)name
{
    CustomEqualizerProfiles *customProfiles = [self storedCustomEqualizerProfiles];
    if (name.length == 0 || index >= customProfiles.profiles.count) {
        return;
    }

    customProfiles.profiles[index].name = name;
    [self storeCustomEqualizerProfiles:customProfiles];
}

- (void)deleteCustomEqualizerProfileAtIndex:(NSUInteger)index
{
    CustomEqualizerProfiles *customProfiles = [self storedCustomEqualizerProfiles];
    if (index >= customProfiles.profiles.count) {
        return;
    }

    NSMutableArray<CustomEqualizerProfile *> *profiles = [customProfiles.profiles mutableCopy];
    [profiles removeObjectAtIndex:index];
    customProfiles.profiles = profiles;
    [self storeCustomEqualizerProfiles:customProfiles];

    NSUserDefaults *userDefaults = [NSUserDefaults standardUserDefaults];
    if (![userDefaults boolForKey:kVLCCustomProfileEnabled]) {
        return;
    }

    NSInteger selectedIndex = [userDefaults integerForKey:kVLCSettingEqualizerProfile];
    if (selectedIndex == (NSInteger)index) {
        [self applyEqualizerPreset:0];
    } else if (selectedIndex > (NSInteger)index) {
        [userDefaults setInteger:selectedIndex - 1 forKey:kVLCSettingEqualizerProfile];
    }
}

- (void)moveCustomEqualizerProfileAtIndex:(NSUInteger)index up:(BOOL)up
{
    CustomEqualizerProfiles *customProfiles = [self storedCustomEqualizerProfiles];
    NSUInteger profileCount = customProfiles.profiles.count;
    if (index >= profileCount || (up && index == 0) || (!up && index + 1 >= profileCount)) {
        return;
    }

    NSUInteger targetIndex = up ? index - 1 : index + 1;
    NSMutableArray<CustomEqualizerProfile *> *profiles = [customProfiles.profiles mutableCopy];
    [profiles exchangeObjectAtIndex:index withObjectAtIndex:targetIndex];
    customProfiles.profiles = profiles;
    [self storeCustomEqualizerProfiles:customProfiles];

    NSUserDefaults *userDefaults = [NSUserDefaults standardUserDefaults];
    if (![userDefaults boolForKey:kVLCCustomProfileEnabled]) {
        return;
    }

    NSInteger selectedIndex = [userDefaults integerForKey:kVLCSettingEqualizerProfile];
    if (selectedIndex == (NSInteger)index) {
        [userDefaults setInteger:targetIndex forKey:kVLCSettingEqualizerProfile];
    } else if (selectedIndex == (NSInteger)targetIndex) {
        [userDefaults setInteger:index forKey:kVLCSettingEqualizerProfile];
    }
}
#endif

#pragma mark - AVAudioSession Notification Observers

- (BOOL)isExternalAudioPlaybackDeviceConnected
{
    /* check what output device is currently connected
     * this code assumes that everything which is not a builtin speaker, must be external */
    NSArray *outputs = [[AVAudioSession sharedInstance] currentRoute].outputs;
    AVAudioSessionPortDescription *outputDescription = outputs.firstObject;
    return ![outputDescription.portType isEqualToString:AVAudioSessionPortBuiltInSpeaker];
}

- (void)audioSessionRouteChange:(NSNotification *)notification
{
    NSDictionary *userInfo = notification.userInfo;
    NSInteger routeChangeReason = [[userInfo valueForKey:AVAudioSessionRouteChangeReasonKey] integerValue];

    if (routeChangeReason == AVAudioSessionRouteChangeReasonRouteConfigurationChange)
        return;

    BOOL externalAudioPlaybackDeviceConnected = [self isExternalAudioPlaybackDeviceConnected];

    if (_externalAudioPlaybackDeviceConnected && !externalAudioPlaybackDeviceConnected && [_mediaPlayer isPlaying]) {
        APLog(@"Pausing playback as previously connected external audio playback device was removed");
        [_mediaPlayer pause];

        [self savePlaybackState];

        [[NSNotificationCenter defaultCenter] postNotificationName:VLCPlaybackServicePlaybackDidPause object:self];
    }
    _externalAudioPlaybackDeviceConnected = externalAudioPlaybackDeviceConnected;
}

#pragma mark - Managing the media item

- (VLCMedia *)currentlyPlayingMedia
{
    return _mediaPlayer.media;
}

- (VLCMLMedia *)currentlyPlayingLibraryMedia
{
    return _currentlyPlayingLibraryMedia;
}

#pragma mark - metadata handling
- (void)performNavigationAction:(VLCMediaPlaybackNavigationAction)action
{
    [_mediaPlayer performNavigationAction:action];
}
- (void)mediaDidFinishParsing:(VLCMedia *)aMedia
{
    dispatch_async(dispatch_get_main_queue(), ^{
        [self setNeedsMetadataUpdate];
        [self restoreAudioAndSubtitleTrack];
    });
}

- (void)mediaPlayerSubitemsChanged:(VLCMedia *)media
{
    dispatch_async(dispatch_get_main_queue(), ^{
        [self _expandMediaList:media.subitems forMedia:media];
    });
}

- (void)mediaPlayerLengthChanged:(int64_t)length
{
    VLCMedia *media = self.currentlyPlayingMedia;
    if (!media)
        return;

    dispatch_async(dispatch_get_main_queue(), ^{
        NSUInteger index = self->_mediaList ? [self->_mediaList indexOfMedia:media] : NSNotFound;
        if (index == NSNotFound)
            return;

        VLCMedia *queuedMedia = [self->_mediaList mediaAtIndex:index];
        NSString *displayDuration = [self queueDurationForMedia:queuedMedia libraryMedia:nil];
        if ([self->_lastDurationMedia isEqual:queuedMedia] && [self->_lastQueueDuration isEqualToString:displayDuration])
            return;
        self->_lastDurationMedia = queuedMedia;
        self->_lastQueueDuration = displayDuration;
        [[NSNotificationCenter defaultCenter] postNotificationName:VLCPlaybackServiceMediaDurationDidChange
                                                            object:self
                                                          userInfo:@{@"media": queuedMedia}];
    });
}

- (void)_expandMediaList:(VLCMediaList *)subitems forMedia:(VLCMedia *)parentMedia
{
    NSAssert(NSThread.isMainThread, @"Queue changes must run on the main thread");
    NSUInteger parentIndex = _mediaList ? [_mediaList indexOfMedia:parentMedia] : NSNotFound;
    if (parentIndex == NSNotFound)
        return;

    [subitems lock];
    NSUInteger subitemsCount = subitems.count;
    NSMutableArray<VLCMedia *> *children = [NSMutableArray arrayWithCapacity:subitemsCount];
    NSMutableSet<NSString *> *seenURLs = [NSMutableSet setWithCapacity:subitemsCount];
    for (NSUInteger i = 0; i < subitemsCount; i++) {
        VLCMedia *child = [subitems mediaAtIndex:i];
        NSString *url = child.url.absoluteString;
        if (url && [seenURLs containsObject:url])
            continue;
        if (url)
            [seenURLs addObject:url];
        [children addObject:child];
    }
    [subitems unlock];
    if (children.count == 0)
        return;

    [_mediaList lock];
    NSUInteger count = _mediaList.count;
    NSMutableArray<VLCMedia *> *entries = [NSMutableArray arrayWithCapacity:count - 1 + children.count];
    for (NSUInteger i = 0; i < count; i++) {
        if (i == parentIndex)
            [entries addObjectsFromArray:children];
        else
            [entries addObject:[_mediaList mediaAtIndex:i]];
    }
    [_mediaList unlock];

    VLCMedia *playing = self.currentlyPlayingMedia;
    VLCMedia *selected = [parentMedia isEqual:playing] ? children.firstObject : playing;
    _mediaList = [[VLCMediaList alloc] initWithArray:entries];
    if (_shuffleMode) {
        NSMutableArray<VLCMedia *> *effective = [NSMutableArray arrayWithCapacity:entries.count];
        [_shuffledList lock];
        NSUInteger shuffledCount = _shuffledList.count;
        for (NSUInteger i = 0; i < shuffledCount; i++) {
            VLCMedia *entry = [_shuffledList mediaAtIndex:i];
            if ([entry isEqual:parentMedia])
                [effective addObjectsFromArray:children];
            else
                [effective addObject:entry];
        }
        [_shuffledList unlock];
        if (effective.count == 0)
            [effective addObjectsFromArray:entries];
        _shuffledList = [[VLCMediaList alloc] initWithArray:effective];
        @synchronized (_shuffledOrder) {
            [_shuffledOrder removeAllObjects];
            for (VLCMedia *entry in effective)
                [_shuffledOrder addObject:@([_mediaList indexOfMedia:entry])];
        }
    }
    VLCMediaList *effectiveList = _shuffleMode ? _shuffledList : _mediaList;
    NSUInteger selectedIndex = selected ? [effectiveList indexOfMedia:selected] : NSNotFound;
    _currentIndex = selectedIndex != NSNotFound ? selectedIndex : 0;
    _listPlayer.mediaList = effectiveList;
    [self setNeedsMediaListSave];

    [[NSNotificationCenter defaultCenter] postNotificationName:VLCPlaybackServiceMediaListDidChange object:self];
    if ([self.delegate respondsToSelector:@selector(reloadPlayQueue)])
        [self.delegate reloadPlayQueue];
}

- (void)mediaMetaDataDidChange:(VLCMedia*)aMedia
{
    dispatch_async(dispatch_get_main_queue(), ^{
        [self setNeedsMetadataUpdate];
    });
}

- (void)setNeedsMetadataUpdate
{
    [self setNeedsMetadataUpdateForMedia:self->_mediaPlayer.media];
}

- (void)setNeedsMetadataUpdateForMedia:(VLCMedia *)playingMedia
{
    VLCMLMedia *media = playingMedia ? [VLCMLMedia mediaForPlayingMedia:playingMedia] : nil;
    _currentlyPlayingLibraryMedia = media;
    _metadataMediaURL = playingMedia.url;
    [_metadata updateMetadataFromMedia:media mediaPlayer:_mediaPlayer];

    [self recoverDisplayedMetadata];
}

- (void)setNeedsPlaybackStateUpdate
{
    VLCMedia *playingMedia = _mediaPlayer.media;
    NSURL *playingMediaURL = playingMedia.url;

    if (!playingMedia || _metadata.hasPlaceholderArtwork
        || (_metadataMediaURL != playingMediaURL && ![_metadataMediaURL isEqual:playingMediaURL])) {
        [self setNeedsMetadataUpdateForMedia:playingMedia];
        return;
    }

    [_metadata updatePlaybackStateFromMediaPlayer:_mediaPlayer];

    [self recoverDisplayedMetadata];
}

- (void)_restorePlaybackPosition:(float)position
{
    if (_mediaPlayer.isSeekable) {
        _positionToRestore = .0;
        [self setPlaybackPosition:position];
        APLog(@"restored playback position to %.4f", position);
        return;
    }

    _positionToRestore = position;
    APLog(@"media is not seekable yet, deferring playback position restore to %.4f", position);
}

- (void)_restorePendingPlaybackPositionIfNeeded
{
    if (_positionToRestore <= .0 || !_mediaPlayer.isSeekable) {
        return;
    }

    [self _restorePlaybackPosition:_positionToRestore];
}

- (BOOL)_applyStartPositionIfNeeded
{
    _positionToRestore = .0;

    if (_startPosition < .0) {
        return NO;
    }

    float startPosition = _startPosition;
    _startPosition = -1.;
    [self _restorePlaybackPosition:startPosition];
    return YES;
}

- (void)_recoverLastPlaybackState
{
    VLCMedia *media = _mediaPlayer.media;
    VLCMLMedia *libraryMedia = [VLCMLMedia mediaForPlayingMedia:media];
    if (!libraryMedia) return;

    VLCMediaList *mediaList = [_listPlayer mediaList];
    NSUInteger mediaIndex = [mediaList indexOfMedia:media];

    /* continue playback for the first item even if repeating */
    if (self.repeatMode != VLCDoNotRepeat && mediaIndex != _itemInMediaListToBePlayedFirst) {
        return;
    }

    CGFloat lastPosition = libraryMedia.progress;

    if (lastPosition > .0) {
        NSInteger continuePlayback;

        if ([libraryMedia isWatched]) {
            return;
        }

        if (libraryMedia.nbSubscriptions > 0) {
            continuePlayback = 1;
        } else if (libraryMedia.type == VLCMLMediaTypeAudio) {
            if (!libraryMedia.isPodcast) {
                return;
            }
            continuePlayback = [[[NSUserDefaults standardUserDefaults] objectForKey:kVLCSettingContinueAudioPlayback] integerValue];
        } else {
            continuePlayback = [[[NSUserDefaults standardUserDefaults] objectForKey:kVLCSettingContinuePlayback] integerValue];
        }

        #if TARGET_OS_IOS
        if (continuePlayback == 0 && [self _carPlayIsConnected]) {
            continuePlayback = 1;
        }
        #endif

        if (continuePlayback == 1) {
            [self _restorePlaybackPosition:lastPosition];
        } else if (continuePlayback == 0) {
            #if TARGET_OS_IOS
            UIAlertController *alertController = [UIAlertController alertControllerWithTitle:NSLocalizedString(@"CONTINUE_PLAYBACK", nil) message:[NSString stringWithFormat:NSLocalizedString(@"CONTINUE_PLAYBACK_LONG", nil), libraryMedia.title] preferredStyle:UIAlertControllerStyleAlert];

            UIAlertAction *cancelAction = [UIAlertAction actionWithTitle:NSLocalizedString(@"BUTTON_CANCEL", nil) style:UIAlertActionStyleCancel handler:^(UIAlertAction * _Nonnull action) {
                [[NSNotificationCenter defaultCenter] postNotificationName:VLCPlaybackServicePlaybackDidStart object:self];
            }];
            UIAlertAction *continueAction = [UIAlertAction actionWithTitle:NSLocalizedString(@"BUTTON_CONTINUE", nil) style:UIAlertActionStyleDefault handler:^(UIAlertAction * _Nonnull action) {
                [self _restorePlaybackPosition:lastPosition];
                [[NSNotificationCenter defaultCenter] postNotificationName:VLCPlaybackServicePlaybackDidStart object:self];
            }];

            [alertController addAction:cancelAction];
            [alertController addAction:continueAction];

            [[UIApplication sharedApplication].topViewController presentViewController:alertController
                                                                              animated:YES
                                                                            completion:nil];
            #elif TARGET_OS_WATCH
            [_swiftUIDialogProvider showContinuePlaybackDialogWithMediaTitle:libraryMedia.title completion:^(BOOL shouldContinue) {
                if (shouldContinue) {
                    [self _restorePlaybackPosition:lastPosition];
                }
                [[NSNotificationCenter defaultCenter] postNotificationName:VLCPlaybackServicePlaybackDidStart object:self];
            }];
            #endif
        }
    }
}

#if TARGET_OS_IOS
- (BOOL)_carPlayIsConnected
{
    for (UIScene *scene in [UIApplication sharedApplication].connectedScenes) {
        if ([scene.session.role isEqualToString:@"CPTemplateApplicationSceneSessionRoleApplication"]) {
            return YES;
        }
    }
    return NO;
}
#endif

- (void)_findCachedSubtitlesForMedia:(VLCMedia *)media
{
    /* if we already enforce a subtitle e.g. through Google Drive, don't try to find another */
    if (_pathToExternalSubtitlesFile) {
        return;
    }
    NSURL *mediaURL = media.url;
    if (mediaURL.isFileURL) {
        /* let's see if it is in the Inbox folder or outside our Documents folder and if yes, maybe we have a cached subtitles file? */
        NSArray *searchPaths = NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES);
        NSString *documentFolderPath = [searchPaths firstObject];
        NSString *potentialInboxFolderPath = [documentFolderPath stringByAppendingPathComponent:@"Inbox"];
        NSFileManager *fileManager = [NSFileManager defaultManager];
        NSString *mediaURLpath = mediaURL.path;
        if ([mediaURLpath containsString:potentialInboxFolderPath] && ![mediaURLpath containsString:documentFolderPath]) {
            NSString *mediaFileName = mediaURL.path.lastPathComponent.stringByDeletingPathExtension;
            searchPaths = NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES);
            NSString *cachefolderPath = [searchPaths.firstObject stringByAppendingPathComponent:kVLCSubtitlesCacheFolderName];

            NSDirectoryEnumerator *folderEnumerator = [fileManager enumeratorAtURL:[NSURL fileURLWithPath:cachefolderPath]
                                                        includingPropertiesForKeys:@[NSURLNameKey]
                                                                           options:NSDirectoryEnumerationSkipsSubdirectoryDescendants
                                                                      errorHandler:nil];
            NSString *theSubtitleFileName;
            for (NSURL *theURL in folderEnumerator) {
                NSString *iter;
                [theURL getResourceValue:&iter forKey:NSURLNameKey error:NULL];

                if ([iter hasPrefix:mediaFileName]) {
                    theSubtitleFileName = iter;
                    break;
                }
            }

            NSURL *subtitleURL = [NSURL fileURLWithPath:[cachefolderPath stringByAppendingPathComponent:theSubtitleFileName]];
            [_mediaPlayer addPlaybackSlave:subtitleURL type:VLCMediaPlaybackSlaveTypeSubtitle enforce:YES];
        }
    }
}

- (void)recoverDisplayedMetadata
{
    if ([self.delegate respondsToSelector:@selector(displayMetadataForPlaybackService:metadata:)])
        [self.delegate displayMetadataForPlaybackService:self metadata:_metadata];
}

- (void)recoverPlaybackState
{
    if ([self.delegate respondsToSelector:@selector(mediaPlayerStateChanged:isPlaying:currentMediaHasTrackToChooseFrom:currentMediaHasChapters:forPlaybackService:)])
        [self.delegate mediaPlayerStateChanged:_mediaPlayer.state
                                     isPlaying:self.isPlaying
              currentMediaHasTrackToChooseFrom:self.currentMediaHasTrackToChooseFrom
                       currentMediaHasChapters:self.currentMediaHasChapters
                         forPlaybackService:self];
    if ([self.delegate respondsToSelector:@selector(prepareForMediaPlayback:)])
        [self.delegate prepareForMediaPlayback:self];
}

- (void)disableSubtitlesIfNeeded
{
    if ([[NSUserDefaults standardUserDefaults] boolForKey:kVLCSettingDisableSubtitles]) {
        [_mediaPlayer deselectAllTextTracks];
        _primaryVideoSubtitleTrackId = nil;
        _secondaryVideoSubtitleTrackId = nil;
    }
}

- (void)scheduleSleepTimerWithInterval:(NSTimeInterval)timeInterval
{
    [_sleepTimer invalidate];
    _stopAfterCurrentItem = NO;
    _sleepTimerInterval = timeInterval;
    _sleepTimer = [NSTimer scheduledTimerWithTimeInterval:timeInterval target:self selector:@selector(sleepTimerFired) userInfo:nil repeats:NO];
    [[NSNotificationCenter defaultCenter] postNotificationName:VLCPlaybackServiceSleepTimerDidChange object:self];
}

- (void)cancelSleepTimer
{
    if (!_sleepTimer) {
        return;
    }

    [_sleepTimer invalidate];
    _sleepTimer = nil;
    _sleepTimerInterval = 0;
    [[NSNotificationCenter defaultCenter] postNotificationName:VLCPlaybackServiceSleepTimerDidChange object:self];
}

- (void)sleepTimerFired
{
    [self cancelSleepTimer];
    [self _stopPlayback];
}

- (void)setStopAfterCurrentItem:(BOOL)stopAfterCurrentItem
{
    if (_stopAfterCurrentItem == stopAfterCurrentItem) {
        return;
    }

    _stopAfterCurrentItem = stopAfterCurrentItem;
    if (stopAfterCurrentItem) {
        [_sleepTimer invalidate];
        _sleepTimer = nil;
        _sleepTimerInterval = 0;
    }
    [[NSNotificationCenter defaultCenter] postNotificationName:VLCPlaybackServiceSleepTimerDidChange object:self];
}

- (BOOL)isPlayingOnExternalScreen
{
#if TARGET_OS_WATCH
    return NO;
#else
    BOOL hasExternalWindow = [VLCAppCoordinator sharedInstance].externalWindow != nil;
#if TARGET_OS_IOS
    return (_renderer || hasExternalWindow);
#else
    return hasExternalWindow;
#endif
#endif
}

#pragma mark - background interaction

- (void)applicationWillResignActive:(NSNotification *)aNotification
{
    [self savePlaybackState];

    if (![self isPlayingOnExternalScreen]
        && ![[[NSUserDefaults standardUserDefaults] objectForKey:kVLCSettingContinueAudioInBackgroundKey] boolValue]) {
        if ([_mediaPlayer isPlaying]) {
            [_mediaPlayer pause];
            _shouldResumePlaying = YES;
        }
    }
}

- (void)applicationDidEnterBackground:(NSNotification *)notification
{
#if !TARGET_OS_WATCH
    _preBackgroundWrapperView = _videoOutputViewWrapper;

#if TARGET_OS_IOS
    if (_renderer) {
        // A separate media player playing silence keeps the application alive in
        // background exclusively for Chromecast.
        if (!_backgroundDummyPlayer) {
            _backgroundDummyPlayer = [[VLCMediaPlayer alloc] initWithOptions:@[@"--demux=rawaud"]];
            _backgroundDummyPlayer.media = [[VLCMedia alloc] initWithPath:@"/dev/zero"];
        }
        [_backgroundDummyPlayer play];
    }
#endif
#endif

#if !TARGET_OS_WATCH
    [self saveCurrentMediaList];
#endif
}

- (void)applicationWillEnterForeground:(NSNotification *)notification
{
#if !TARGET_OS_WATCH
    if (_preBackgroundWrapperView) {
        [self setVideoOutputView:_preBackgroundWrapperView];
        _preBackgroundWrapperView = nil;
    }

#if TARGET_OS_IOS
    if (_renderer) {
        [_backgroundDummyPlayer stop];
    }
#endif

    if (_shouldResumePlaying) {
        _shouldResumePlaying = NO;
        [_listPlayer play];
    }
#endif
}

#pragma mark - helpers

- (NSDictionary *)mediaOptionsDictionary
{
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    return @{ kVLCSettingNetworkCaching : [defaults objectForKey:kVLCSettingNetworkCaching],
              kVLCSettingTextEncoding : [defaults objectForKey:kVLCSettingTextEncoding],
              kVLCSettingSkipLoopFilter : [defaults objectForKey:kVLCSettingSkipLoopFilter],
              kVLCSettingHardwareDecoding : [defaults objectForKey:kVLCSettingHardwareDecoding],
              kVLCSettingNetworkRTSPTCP : [defaults objectForKey:kVLCSettingNetworkRTSPTCP],
              kVLCSettingNetworkRTSPHTTP : [defaults objectForKey:kVLCSettingNetworkRTSPHTTP]
    };
}

- (void)savePlaybackState
{
    BOOL activePlaybackSession = self.isPlaying || _playerIsSetup;
    if (activePlaybackSession && _openedMedia)
        [[VLCAppCoordinator sharedInstance].mediaLibraryService savePlaybackStateOf:_openedMedia from:self];
}

- (BOOL)mediaListContains:(NSURL *)url
{
    for (int index = 0; index < _mediaList.count; index++) {
        if ([[_mediaList mediaAtIndex:index].url isEqual:url]) {
            return YES;
        }
    }

    return NO;
}

- (void)removeMediaFromMediaListAtIndex:(NSUInteger)index
{
    BOOL shuffled = _shuffleMode && _shuffledList;
    VLCMediaList *list = shuffled ? _shuffledList : _mediaList;
    VLCMedia *media = [list mediaAtIndex:index];
    if (!media)
        return;

    BOOL deleteCurrentMedia = [media isEqual:self.currentlyPlayingMedia];
    NSUInteger mediaListIndex = [_mediaList indexOfMedia:media];
    [_mediaList removeMediaAtIndex:mediaListIndex];
    if (shuffled) {
        [_shuffledList removeMediaAtIndex:index];
        @synchronized (_shuffledOrder) {
            if (index < _shuffledOrder.count)
                [_shuffledOrder removeObjectAtIndex:index];
            NSUInteger orderCount = _shuffledOrder.count;
            for (NSUInteger i = 0; i < orderCount; i++) {
                NSUInteger entry = [_shuffledOrder[i] unsignedIntegerValue];
                if (entry > mediaListIndex)
                    _shuffledOrder[i] = @(entry - 1);
            }
        }
    }
    if (!deleteCurrentMedia && (NSInteger)index < _currentIndex)
        _currentIndex -= 1;
    [self setNeedsMediaListSave];

    [[NSNotificationCenter defaultCenter] postNotificationName:VLCPlaybackServiceMediaListDidChange object:self];
    if ([self.delegate respondsToSelector:@selector(reloadPlayQueue)])
        [self.delegate reloadPlayQueue];

    if (deleteCurrentMedia && _mediaList.count == 1) {
        _currentIndex = 0;
        [_listPlayer playItemAtNumber:@(_currentIndex)];
    } else if (deleteCurrentMedia) {
        _currentIndex = (NSInteger)index - 1;
        [self next];
    }
}

- (void)setNeedsMediaListSave
{
#if !TARGET_OS_WATCH
    if (_needsMediaListSave)
        return;

    _needsMediaListSave = YES;
    dispatch_async(dispatch_get_main_queue(), ^{
        self->_needsMediaListSave = NO;
        [self saveCurrentMediaList];
    });
#endif
}

#if !TARGET_OS_WATCH

- (void)saveCurrentlyPlayingMediaIdentifier {
    VLCMLIdentifier identifier = _currentlyPlayingLibraryMedia ? _currentlyPlayingLibraryMedia.identifier : -1;
    [[NSUserDefaults standardUserDefaults] setInteger:identifier forKey:kVLCLastPlayedMediaIdentifier];
}

- (NSURL *)savedMediaListURL
{
    NSString *fileName = [NSLocalizedString(@"LAST_PLAYED_MEDIALIST", nil) stringByAppendingPathExtension:@"m3u"];
    NSURL *appSupportURL = [[NSFileManager defaultManager] URLsForDirectory:NSApplicationSupportDirectory inDomains:NSUserDomainMask].firstObject;
    return [appSupportURL URLByAppendingPathComponent:fileName];
}

- (void) saveCurrentMediaList {
    if (_mediaList.count == 0)
        return;

    NSString *appSupportDir = [NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory, NSUserDomainMask, YES) lastObject];
    if (![[NSFileManager defaultManager] fileExistsAtPath:appSupportDir isDirectory:NULL]) {
        NSError *error = nil;
        if (![[NSFileManager defaultManager] createDirectoryAtPath:appSupportDir withIntermediateDirectories:YES attributes:nil error:&error]) {
            NSLog(@"Failed to create App Support directory: %@", error.localizedDescription);
        }
    }

    NSURL *fileURL = [self savedMediaListURL];
    NSURL *appSupportURL = fileURL.URLByDeletingLastPathComponent;
    [[NSFileManager defaultManager] removeItemAtURL:fileURL error:nil];

    NSError *error = nil;
    if (![_mediaList writeM3UToURL:fileURL relativeToDirectory:appSupportURL error:&error]) {
        APLog(@"Failed to write M3U for saving medialist: %@", error);
        return;
    }
}
#endif

#pragma mark - Renderer

#if TARGET_OS_IOS
- (void)setRenderer:(VLCRendererItem * __nullable)renderer
{
    _renderer = renderer;
    [_mediaPlayer setRendererItem:_renderer];
}
#endif

#pragma mark - PlayerDisplayController

#if !TARGET_OS_WATCH
- (void)setPlayerDisplayController:(VLCPlayerDisplayController *)playerDisplayController
{
    _playerDisplayController = playerDisplayController;
}

- (void)setPlayerHidden:(BOOL)hidden
{
    [_playerDisplayController setEditing:hidden];
    [_playerDisplayController dismissPlaybackView];
}
#endif

#pragma mark - VLCMediaListPlayerDelegate

- (void)mediaListPlayer:(VLCMediaListPlayer *)player nextMedia:(VLCMedia *)media
{
    dispatch_async(dispatch_get_main_queue(), ^{
        if (self->_stopAfterCurrentItem) {
            self->_sessionWillRestart = NO;
            [self _stopPlayback];
            return;
        }

#if !TARGET_OS_TV && !TARGET_OS_WATCH
        [self _findCachedSubtitlesForMedia:media];
#endif

        media.delegate = self;

        if ([self->_delegate respondsToSelector:@selector(playbackService:nextMedia:)]) {
            [self->_delegate playbackService:self nextMedia:media];
        }

        VLCMediaList *currentMediaList = (self->_shuffleMode && self->_shuffledList) ? self->_shuffledList : self->_mediaList;
        NSUInteger foundIndex = [currentMediaList indexOfMedia:media];
        if (foundIndex != NSNotFound)
            self->_currentIndex = (NSInteger)foundIndex;

        [self setNeedsMetadataUpdateForMedia:media];
        self->_currentlyPlayingLibraryMedia.isNew = NO;
        [self->_metadata resetExposedTimingWithDuration:@(self->_currentlyPlayingLibraryMedia.duration / 1000.)];

        [[NSNotificationCenter defaultCenter] postNotificationName:VLCPlaybackServicePlaybackDidMoveOnToNextItem
                                                            object:self];
    });
}

#pragma mark - VLCDrawable

#if !TARGET_OS_WATCH
- (void)addSubview:(UIView *)view {
    [_actualVideoOutputView addSubview:view];
    view.frame = _actualVideoOutputView.bounds;
}

- (CGRect)bounds { 
    return [_actualVideoOutputView bounds];
}
#endif

#pragma mark - VLCPictureInPictureDrawable

#if !TARGET_OS_WATCH
- (void (^)(id<VLCPictureInPictureWindowControlling>))pictureInPictureReady {
    __weak typeof(self) drawable = self;
    return ^(id<VLCPictureInPictureWindowControlling> pipController){
        drawable.pipController = pipController;
        drawable.pipController.stateChangeEventHandler = ^(BOOL isEnabled) {
            drawable.isPipEnabled = isEnabled;
            if ([drawable.delegate respondsToSelector:@selector(pictureInPictureStateDidChange:)])
                [drawable.delegate pictureInPictureStateDidChange:isEnabled];
        };
    };
}

- (void)togglePictureInPicture {
    if (self.isPipEnabled)
        [self.pipController stopPictureInPicture];
    else
        [self.pipController startPictureInPicture];
}
#endif

#if !TARGET_OS_WATCH
#pragma mark - Snapshot

- (void)saveSnapshotWithCompletion:(void (^)(BOOL success, NSError *_Nullable error))completion {
    NSString *tempDir = NSTemporaryDirectory();
    NSString *fileName = [NSString stringWithFormat:@"vlc_snapshot_%@.png", [[NSUUID UUID] UUIDString]];
    NSString *snapshotPath = [tempDir stringByAppendingPathComponent:fileName];

    [_mediaPlayer saveVideoSnapshotAt:snapshotPath withWidth:0 andHeight:0];

    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_DEFAULT, 0), ^{
        NSFileManager *fileManager = [NSFileManager defaultManager];
        int maxAttempts = 40;
        int attempts = 0;

        while (![fileManager fileExistsAtPath:snapshotPath] && attempts < maxAttempts) {
            [NSThread sleepForTimeInterval:0.05];
            attempts++;
        }

        if (![fileManager fileExistsAtPath:snapshotPath]) {
            if (completion) {
                NSError *error = [NSError errorWithDomain:@"VLCPlaybackService"
                                                     code:-1
                                                 userInfo:@{NSLocalizedDescriptionKey: @"Snapshot file was not created"}];
                dispatch_async(dispatch_get_main_queue(), ^{
                    completion(NO, error);
                });
            }
            return;
        }

        UIImage *snapshot = [UIImage imageWithContentsOfFile:snapshotPath];
        [fileManager removeItemAtPath:snapshotPath error:nil];

        if (!snapshot) {
            if (completion) {
                NSError *error = [NSError errorWithDomain:@"VLCPlaybackService"
                                                     code:-2
                                                 userInfo:@{NSLocalizedDescriptionKey: @"Failed to load snapshot image"}];
                dispatch_async(dispatch_get_main_queue(), ^{
                    completion(NO, error);
                });
            }
            return;
        }

        [[PHPhotoLibrary sharedPhotoLibrary] performChanges:^{
            [PHAssetChangeRequest creationRequestForAssetFromImage:snapshot];
        } completionHandler:^(BOOL success, NSError *error) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (completion) {
                    completion(success, error);
                }
            });
        }];
    });
}
#endif

#pragma mark - Widgets

#if TARGET_OS_IOS
- (UIImage *)scaledWidgetArtwork:(UIImage *)artwork
{
    const CGFloat maximumSize = 512.;
    CGSize size = artwork.size;
    if (size.width <= 0 || size.height <= 0) {
        return artwork;
    }

    CGFloat scale = MIN(maximumSize / size.width, maximumSize / size.height);
    if (scale >= 1.) {
        return artwork;
    }

    CGSize targetSize = CGSizeMake(floor(size.width * scale), floor(size.height * scale));
    UIGraphicsImageRendererFormat *format = [UIGraphicsImageRendererFormat defaultFormat];
    format.scale = 1.;
    format.opaque = YES;

    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:targetSize format:format];
    return [renderer imageWithActions:^(UIGraphicsImageRendererContext *context) {
        [artwork drawInRect:(CGRect){ .origin = CGPointZero, .size = targetSize }];
    }];
}

- (void)saveMediaForWidget
{
    VLCMedia *currentMedia = self.currentlyPlayingMedia;
    if (!currentMedia || ![VLCAppCoordinator sharedInstance].mediaLibraryService.isPlaybackHistoryEnabled) {
        return;
    }

    VLCMLMedia *mlMedia = [VLCMLMedia mediaForPlayingMedia:currentMedia];
    VLCMLArtist *artist = mlMedia.artist;

    if (!mlMedia || !artist) {
        return;
    }

    UIImage *thumbnailImage = mlMedia.thumbnailImage ?: [VLCPlaceholderArtwork placeholderImageForName:mlMedia.placeholderName
                                                                                             pixelSize:512.];

    NSString *albumName = mlMedia.title;
    NSString *artistName = artist.name ?: @"";
    NSString *mediaURL = currentMedia.url.lastPathComponent ?: @"";

    dispatch_async(dispatch_get_global_queue(DISPATCH_QUEUE_PRIORITY_LOW, 0), ^{
        NSData *imageData = UIImageJPEGRepresentation([self scaledWidgetArtwork:thumbnailImage], .8);
        NSString *stringData = [imageData base64EncodedStringWithOptions:NSDataBase64Encoding64CharacterLineLength];

        if (!stringData) {
            return;
        }

        UIColor *averageColor = [thumbnailImage averageColor];
        CGFloat red, green, blue, alpha;

        if (![averageColor getRed:&red green:&green blue:&blue alpha:&alpha]) {
            red = green = blue = alpha = 0;
        }

        NSDictionary *color = @{
            @"red": @(red),
            @"green": @(green),
            @"blue": @(blue),
            @"alpha": @(alpha)
        };

        NSDictionary *object = @{
            @"albumName": albumName,
            @"artistName": artistName,
            @"imageData": stringData,
            @"mediaURL": mediaURL,
            @"color": color
        };

        NSError *error = nil;
        NSData *mediaData = [NSJSONSerialization dataWithJSONObject:object options:0 error:&error];

        NSString *groupIdentifier = [[NSBundle mainBundle] objectForInfoDictionaryKey:@"MLKitGroupIdentifier"];
        if (mediaData && groupIdentifier) {
            NSUserDefaults *sharedDefaults = [[NSUserDefaults alloc] initWithSuiteName:groupIdentifier];
            [sharedDefaults setObject:mediaData forKey:@"media"];
        }

        dispatch_async(dispatch_get_main_queue(), ^{
            if ([self.delegate respondsToSelector:@selector(updateWidgetsIfNeeded)]) {
                [self.delegate updateWidgetsIfNeeded];
            }
        });
    });
}
#endif
@end
