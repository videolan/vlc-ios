/*****************************************************************************
 * VLC for iOS
 *****************************************************************************
 * Copyright (c) 2015-2023 VideoLAN. All rights reserved.
 * $Id$
 *
 * Authors: Felix Paul Kühne <fkuehne # videolan.org>
 *
 * Refer to the COPYING file of the official project for license.
 *****************************************************************************/

#import "VLCFullscreenMovieTVViewController.h"
#import "VLCPlaybackInfoTVViewController.h"
#import "VLCPlaybackInfoTVAnimators.h"
#import "VLCIRTVTapGestureRecognizer.h"
#import "VLCHTTPUploaderController.h"
#import "VLCSiriRemoteGestureRecognizer.h"
#import "VLCNetworkImageView.h"
#import "VLCMetaData.h"
#import "VLCActivityManager.h"

static NSString *VLCTextFileContentsFromData(NSData *data)
{
    NSArray<NSNumber *> *encodings = @[@(NSUTF8StringEncoding),
                                        @(NSUTF16StringEncoding),
                                        @(NSUTF32StringEncoding),
                                        @(NSWindowsCP1252StringEncoding)];
    for (NSNumber *encoding in encodings) {
        NSString *contents = [[NSString alloc] initWithData:data encoding:encoding.unsignedIntegerValue];
        if (contents) {
            return contents;
        }
    }
    return nil;
}

static void VLCPresentTextFileAlert(NSString *title, NSString *message, UIViewController *viewController)
{
    dispatch_async(dispatch_get_main_queue(), ^{
        UIAlertController *alert = [UIAlertController alertControllerWithTitle:title
                                                                       message:message
                                                                preferredStyle:UIAlertControllerStyleAlert];
        [alert addAction:[UIAlertAction actionWithTitle:NSLocalizedString(@"BUTTON_OK", nil)
                                                  style:UIAlertActionStyleDefault
                                                handler:nil]];
        [viewController presentViewController:alert animated:YES completion:nil];
    });
}

@class VLCTextFileReader;
static NSMutableSet<VLCTextFileReader *> *VLCActiveTextFileReaders(void);

@interface VLCTextFileReader : NSObject <VLCMediaPlayerDelegate>
@property (nonatomic, strong) VLCMedia *media;
@property (nonatomic, strong) VLCMediaPlayer *mediaPlayer;
@property (nonatomic, weak) UIViewController *viewController;
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *temporaryFilePath;
@property (nonatomic) BOOL isFinishing;
@property (nonatomic) BOOL didStartReading;
- (instancetype)initWithURL:(NSURL *)url media:(VLCMedia *)media title:(NSString *)title viewController:(UIViewController *)viewController;
- (void)start;
@end

@implementation VLCTextFileReader

- (instancetype)initWithURL:(NSURL *)url media:(VLCMedia *)media title:(NSString *)title viewController:(UIViewController *)viewController
{
    self = [super init];
    if (self) {
        _media = media ?: [VLCMedia mediaWithURL:url];
        _title = [title copy];
        _viewController = viewController;
        _temporaryFilePath = [NSTemporaryDirectory() stringByAppendingPathComponent:
                              [[NSUUID UUID].UUIDString stringByAppendingPathExtension:@"txt"]];
    }
    return self;
}

- (void)start
{
    [_media addOptions:@{@"demuxdump-file" : _temporaryFilePath,
                         @"demux" : @"demuxdump"}];
    _mediaPlayer = [[VLCMediaPlayer alloc] init];
    _mediaPlayer.delegate = self;
    _mediaPlayer.media = _media;
    [_mediaPlayer play];

    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(60.0 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        if (!self.isFinishing) {
            [self finishWithError:NSLocalizedString(@"Unable to read this text file.", nil)];
        }
    });
}

- (void)mediaPlayerStateChanged:(NSNotification *)notification
{
    switch (_mediaPlayer.state) {
        case VLCMediaPlayerStatePlaying:
            _didStartReading = YES;
            break;
        case VLCMediaPlayerStateError:
            [self finishWithError:NSLocalizedString(@"Unable to read this text file.", nil)];
            break;
#if LIBVLC_VERSION_MAJOR == 3
        case VLCMediaPlayerStateEnded:
            [self finishReading];
            break;
#endif
        case VLCMediaPlayerStateStopped:
            if (_didStartReading || [[NSFileManager defaultManager] fileExistsAtPath:_temporaryFilePath]) {
                [self finishReading];
            }
            break;
        default:
            break;
    }
}

- (BOOL)beginFinishing
{
    @synchronized (self) {
        if (_isFinishing) {
            return NO;
        }
        _isFinishing = YES;
        return YES;
    }
}

- (void)finishReading
{
    if (![self beginFinishing]) {
        return;
    }

    dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
        NSError *error = nil;
        NSData *data = [NSData dataWithContentsOfFile:self.temporaryFilePath
                                              options:NSDataReadingMappedIfSafe
                                                error:&error];
        NSString *contents = data ? VLCTextFileContentsFromData(data) : nil;
        if (!contents && !error) {
            error = [NSError errorWithDomain:NSURLErrorDomain
                                        code:NSURLErrorCannotDecodeContentData
                                    userInfo:@{NSLocalizedDescriptionKey: NSLocalizedString(@"Unable to read this text file.", nil)}];
        }

        dispatch_async(dispatch_get_main_queue(), ^{
            if (error) {
                VLCPresentTextFileAlert(self.title, error.localizedDescription, self.viewController);
            } else {
                VLCPresentTextFileAlert(self.title, contents, self.viewController);
            }
            [self cleanup];
        });
    });
}

- (void)finishWithError:(NSString *)message
{
    if (![self beginFinishing]) {
        return;
    }

    VLCPresentTextFileAlert(_title, message, _viewController);
    [self cleanup];
}

- (void)cleanup
{
    _mediaPlayer.delegate = nil;
    if (_mediaPlayer.state != VLCMediaPlayerStateStopped) {
        [_mediaPlayer stop];
    }
    _mediaPlayer = nil;
    _media = nil;
    [[NSFileManager defaultManager] removeItemAtPath:_temporaryFilePath error:nil];
    @synchronized ([VLCTextFileReader class]) {
        [VLCActiveTextFileReaders() removeObject:self];
    }
}

@end

static NSMutableSet<VLCTextFileReader *> *VLCActiveTextFileReaders(void)
{
    static NSMutableSet<VLCTextFileReader *> *readers;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        readers = [[NSMutableSet alloc] init];
    });
    return readers;
}

static void VLCReadTextFileWithMedia(NSURL *url, VLCMedia *media, NSString *title, UIViewController *viewController)
{
    VLCTextFileReader *reader = [[VLCTextFileReader alloc] initWithURL:url media:media title:title viewController:viewController];
    @synchronized ([VLCTextFileReader class]) {
        [VLCActiveTextFileReaders() addObject:reader];
    }
    [reader start];
}

typedef NS_ENUM(NSInteger, VLCPlayerScanState)
{
    VLCPlayerScanStateNone,
    VLCPlayerScanStateForward2,
    VLCPlayerScanStateForward4,
};

@interface VLCFullscreenMovieTVViewController (UIViewControllerTransitioningDelegate) <UIViewControllerTransitioningDelegate, UIGestureRecognizerDelegate>
@end

@interface VLCFullscreenMovieTVViewController ()

@property (nonatomic) CADisplayLink *displayLink;
@property (nonatomic) NSTimer *audioDescriptionScrollTimer;
@property (nonatomic) NSTimer *hidePlaybackControlsViewAfterDelayTimer;
@property (nonatomic) VLCPlaybackInfoTVViewController *infoViewController;
@property (nonatomic) NSNumber *scanSavedPlaybackRate;
@property (nonatomic) VLCPlayerScanState scanState;
@property (nonatomic) NSString *lastArtist;

@property (nonatomic, readonly, getter=isSeekable) BOOL seekable;

@property (nonatomic) NSSet<UIGestureRecognizer *> *simultaneousGestureRecognizers;
@property (nonatomic) BOOL disabledIdleTimer;

@property (nonatomic) BOOL playbackUIShouldHide;

// 360 Support
@property (nonatomic) CGPoint projectionLocation;
@property (nonatomic) CGFloat yaw;
@property (nonatomic) CGFloat pitch;

@end

@implementation VLCFullscreenMovieTVViewController

+ (instancetype)fullscreenMovieTVViewController
{
    return [[self alloc] initWithNibName:nil bundle:nil];
}

+ (void)presentTextFileAtURL:(NSURL *)url
                       media:(VLCMedia *)media
                       title:(NSString *)title
          fromViewController:(UIViewController *)viewController
{
    if (!url) {
        VLCPresentTextFileAlert(title, NSLocalizedString(@"Unable to open this text file.", nil), viewController);
        return;
    }

    void (^finishLoading)(NSData *, NSError *) = ^(NSData *data, NSError *error) {
        if (!data && !error) {
            error = [NSError errorWithDomain:NSURLErrorDomain
                                        code:NSURLErrorCannotDecodeContentData
                                    userInfo:@{NSLocalizedDescriptionKey: NSLocalizedString(@"Unable to read this text file.", nil)}];
        }
        if (error) {
            VLCPresentTextFileAlert(title, error.localizedDescription, viewController);
            return;
        }

        NSString *contents = VLCTextFileContentsFromData(data);
        if (!contents) {
            VLCPresentTextFileAlert(title, NSLocalizedString(@"This text file uses an unsupported encoding.", nil), viewController);
            return;
        }

        VLCPresentTextFileAlert(title, contents, viewController);
    };

    if (url.isFileURL) {
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_USER_INITIATED, 0), ^{
            NSError *error = nil;
            NSData *data = [NSData dataWithContentsOfURL:url options:NSDataReadingMappedIfSafe error:&error];
            finishLoading(data, error);
        });
        return;
    }

    VLCReadTextFileWithMedia(url, media, title, viewController);
}

- (void)viewDidLoad
{
    self.extendedLayoutIncludesOpaqueBars = YES;
    self.edgesForExtendedLayout = UIRectEdgeAll;

    NSNotificationCenter *center = [NSNotificationCenter defaultCenter];
    [center addObserver:self
               selector:@selector(playbackDidStop)
                   name:VLCPlaybackServicePlaybackDidStop
                 object:nil];
    [center addObserver:self
               selector:@selector(playbackDidStop)
                   name:VLCPlaybackServicePlaybackDidFail
                 object:nil];

    _movieView.userInteractionEnabled = NO;

    self.titleLabel.text = @"";

    self.transportBar.bufferStartFraction = 0.0;
    self.transportBar.bufferEndFraction = 1.0;
    self.transportBar.playbackFraction = 0.0;
    self.transportBar.scrubbingFraction = 0.0;

    self.dimmingView.alpha = 0.0;
    self.bottomOverlayView.alpha = 0.0;

    self.bufferingLabel.text = NSLocalizedString(@"PLEASE_WAIT", nil);

    self.pitch = 0;
    self.yaw = 0;

    _disabledIdleTimer = NO;

    NSMutableSet<UIGestureRecognizer *> *simultaneousGestureRecognizers = [NSMutableSet set];

    // Panning and Swiping
    UIPanGestureRecognizer *panGestureRecognizer = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(panGesture:)];
    panGestureRecognizer.delegate = self;
    [self.view addGestureRecognizer:panGestureRecognizer];
    [simultaneousGestureRecognizers addObject:panGestureRecognizer];

    // Button presses
    UITapGestureRecognizer *playpauseGesture = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(playPausePressed)];
    playpauseGesture.allowedPressTypes = @[@(UIPressTypePlayPause)];
    [self.view addGestureRecognizer:playpauseGesture];

    UITapGestureRecognizer *menuTapGestureRecognizer = [[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(menuButtonPressed:)];
    menuTapGestureRecognizer.allowedPressTypes = @[@(UIPressTypeMenu)];
    menuTapGestureRecognizer.delegate = self;
    [self.view addGestureRecognizer:menuTapGestureRecognizer];

    //  IR only recognizer
    UITapGestureRecognizer *upArrowRecognizer = [[VLCIRTVTapGestureRecognizer alloc] initWithTarget:self action:@selector(handleIRPressUp)];
    upArrowRecognizer.allowedPressTypes = @[@(UIPressTypeUpArrow)];
    [self.view addGestureRecognizer:upArrowRecognizer];

    UITapGestureRecognizer *downArrowRecognizer = [[VLCIRTVTapGestureRecognizer alloc] initWithTarget:self action:@selector(showInfoVCIfNotScrubbing)];
    downArrowRecognizer.allowedPressTypes = @[@(UIPressTypeDownArrow)];
    [self.view addGestureRecognizer:downArrowRecognizer];

    UITapGestureRecognizer *leftArrowRecognizer = [[VLCIRTVTapGestureRecognizer alloc] initWithTarget:self action:@selector(handleIRPressLeft)];
    leftArrowRecognizer.allowedPressTypes = @[@(UIPressTypeLeftArrow)];
    [self.view addGestureRecognizer:leftArrowRecognizer];

    UITapGestureRecognizer *rightArrowRecognizer = [[VLCIRTVTapGestureRecognizer alloc] initWithTarget:self action:@selector(handleIRPressRight)];
    rightArrowRecognizer.allowedPressTypes = @[@(UIPressTypeRightArrow)];
    [self.view addGestureRecognizer:rightArrowRecognizer];

    UILongPressGestureRecognizer *rightLongPressGestureRecognizer = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(handleRightLongPress:)];
    rightLongPressGestureRecognizer.allowedPressTypes = @[@(UIPressTypeRightArrow)];
    rightLongPressGestureRecognizer.minimumPressDuration = 0.5;
    [self.view addGestureRecognizer:rightLongPressGestureRecognizer];

    UILongPressGestureRecognizer *leftLongPressGestureRecognizer = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(handleLeftLongPress:)];
    leftLongPressGestureRecognizer.allowedPressTypes = @[@(UIPressTypeLeftArrow)];
    leftLongPressGestureRecognizer.minimumPressDuration = 0.5;
    [self.view addGestureRecognizer:leftLongPressGestureRecognizer];

    // Siri remote arrow presses
    VLCSiriRemoteGestureRecognizer *siriArrowRecognizer = [[VLCSiriRemoteGestureRecognizer alloc] initWithTarget:self action:@selector(handleSiriRemote:)];
    siriArrowRecognizer.delegate = self;
    [self.view addGestureRecognizer:siriArrowRecognizer];
    [simultaneousGestureRecognizers addObject:siriArrowRecognizer];

    self.simultaneousGestureRecognizers = simultaneousGestureRecognizers;

    [super viewDidLoad];
}

- (void)didReceiveMemoryWarning
{
    [super didReceiveMemoryWarning];
    self.infoViewController = nil;
}

#pragma mark - view events

- (void)viewWillAppear:(BOOL)animated
{
    [super viewWillAppear:animated];

    self.audioView.hidden = YES;
    self.audioDescriptionTextView.hidden = YES;
    self.audioTitleLabel.hidden = YES;
    self.audioArtistLabel.hidden = YES;
    self.audioAlbumNameLabel.hidden = YES;

    VLCPlaybackService *vpc = [VLCPlaybackService sharedInstance];
    vpc.delegate = self;

    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    if ([defaults boolForKey:kVLCPlayerShouldRememberState]) {
        vpc.shuffleMode = [defaults boolForKey:kVLCPlayerIsShuffleEnabled];
        vpc.repeatMode = [defaults integerForKey:kVLCPlayerIsRepeatEnabled];
    }

    self.playbackUIShouldHide = [defaults boolForKey:kVLCPlayerUIShouldHide];
    if (self.playbackUIShouldHide) {
        self.activityIndicator.alpha = 0.;
        [self.activityIndicator stopAnimating];
        self.bufferingLabel.hidden = YES;
        self.audioArtworkImageView.image = nil;
        self.audioLargeBackgroundImageView.image = nil;
    } else {
        [self updateThumbnailImageViewsWith:[UIImage imageNamed:@"about-app-icon"]];
    }

    [vpc recoverPlaybackState];
}

- (void)viewDidAppear:(BOOL)animated
{
    [super viewDidAppear:animated];

    VLCPlaybackService *vpc = [VLCPlaybackService sharedInstance];
    [vpc recoverDisplayedMetadata];
    vpc.videoOutputView = nil;
    vpc.videoOutputView = self.movieView;
    [vpc disableSubtitlesIfNeeded];
}

- (void)viewWillDisappear:(BOOL)animated
{
    VLCPlaybackService *vpc = [VLCPlaybackService sharedInstance];
    if (vpc.videoOutputView == self.movieView) {
        vpc.videoOutputView = nil;
    }

    [vpc stopPlayback];

    [self stopAudioDescriptionAnimation];

    /* delete potentially downloaded subs */
    NSArray *searchPaths = NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES);
    NSString* tempSubsDirPath = [searchPaths[0] stringByAppendingPathComponent:@"tempsubs"];
    NSFileManager *fileManager = [NSFileManager defaultManager];
    if ([fileManager fileExistsAtPath:tempSubsDirPath])
        [fileManager removeItemAtPath:tempSubsDirPath error:nil];

    [self enableIdleTimer];

    self.lastArtist = nil;

    [super viewWillDisappear:animated];
}

- (BOOL)canBecomeFirstResponder
{
    return YES;
}

#pragma mark - UIActions
- (void)playPausePressed
{
    [self showPlaybackControlsIfNeededForUserInteraction];

    [self setScanState:VLCPlayerScanStateNone];

    VLCPlaybackService *vpc = [VLCPlaybackService sharedInstance];
    if (self.transportBar.scrubbing) {
        [self selectButtonPressed];
    } else {
        [vpc playPause];
    }
}

- (void)panGesture:(UIPanGestureRecognizer *)panGestureRecognizer
{
    VLCPlaybackService *vpc = [VLCPlaybackService sharedInstance];
    NSInteger currentTitle = [vpc indexOfCurrentTitle];
    if (currentTitle < [vpc numberOfTitles]) {
        NSDictionary *title = [vpc titleDescriptionsDictAtIndex:currentTitle];
        if ([[title objectForKey:VLCTitleDescriptionIsMenu] boolValue]) {
            return;
        }
    }

    switch (panGestureRecognizer.state) {
        case UIGestureRecognizerStateBegan:
        case UIGestureRecognizerStateCancelled:
        case UIGestureRecognizerStateFailed:
            return;
        default:
            break;
    }

    VLCTransportBar *bar = self.transportBar;

    UIView *view = self.view;
    CGPoint translation = [panGestureRecognizer translationInView:view];
    BOOL canScrub = self.canScrub;

    if (!bar.scrubbing) {
        if (ABS(translation.x) > 150.0) {
            if (self.isSeekable && canScrub) {
                [self startScrubbing];
            } else {
                return;
            }
        } else if (translation.y > 200.0) {
            if ([[VLCPlaybackService sharedInstance] currentMediaIs360Video]) {
                if ([VLCPlaybackService sharedInstance].mediaPlayerState == VLCMediaPlayerStatePaused) {
                    panGestureRecognizer.enabled = NO;
                    panGestureRecognizer.enabled = YES;
                    [self showInfoVCIfNotScrubbing];
                }
            } else {
                panGestureRecognizer.enabled = NO;
                panGestureRecognizer.enabled = YES;
                [self showInfoVCIfNotScrubbing];
            }
            return;
        } else {
            return;
        }
    }

    if (!canScrub) {
        return;
    }

    [self showPlaybackControlsIfNeededForUserInteraction];
    [self setScanState:VLCPlayerScanStateNone];

    const CGFloat scaleFactor = 8.0;
    CGFloat fractionInView = translation.x / CGRectGetWidth(view.bounds) / scaleFactor;
    CGFloat scrubbingFraction = MAX(0.0, MIN(bar.scrubbingFraction + fractionInView,1.0));

    if (ABS(scrubbingFraction - bar.playbackFraction)<0.005) {
        scrubbingFraction = bar.playbackFraction;
    } else {
        translation.x = 0.0;
        [panGestureRecognizer setTranslation:translation inView:view];
    }

    [UIView animateWithDuration:0.3
                          delay:0.0
                        options:UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionBeginFromCurrentState
                     animations:^{
        bar.scrubbingFraction = scrubbingFraction;
    }
                     completion:nil];
    [self updateTimeLabelsForScrubbingFraction:scrubbingFraction];
}

- (void)selectButtonPressed
{
    VLCPlaybackService *vpc = [VLCPlaybackService sharedInstance];
    NSInteger currentTitle = [vpc indexOfCurrentTitle];
    if (currentTitle < [vpc numberOfTitles]) {
        NSDictionary *title = [vpc titleDescriptionsDictAtIndex:currentTitle];
        if ([[title objectForKey:VLCTitleDescriptionIsMenu] boolValue]) {
            [vpc performNavigationAction:VLCMediaPlaybackNavigationActionActivate];
            return;
        }
    }

    [self showPlaybackControlsIfNeededForUserInteraction];
    [self setScanState:VLCPlayerScanStateNone];

    VLCTransportBar *bar = self.transportBar;
    if (bar.scrubbing) {
        bar.playbackFraction = bar.scrubbingFraction;
        [self stopScrubbing];
        [vpc setPlaybackPosition:bar.scrubbingFraction];
    } else {
        [vpc playPause];
    }
}

- (void)menuButtonPressed:(UITapGestureRecognizer *)recognizer
{
    VLCTransportBar *bar = self.transportBar;
    if (bar.scrubbing) {
        [UIView animateWithDuration:0.3 animations:^{
            bar.scrubbingFraction = bar.playbackFraction;
            [bar layoutIfNeeded];
        }];
        [self updateTimeLabelsForScrubbingFraction:bar.playbackFraction];
        [self stopScrubbing];
        [self hidePlaybackControlsIfNeededAfterDelay];
    }
}

- (void)showInfoVCIfNotScrubbing
{
    VLCPlaybackService *vpc = [VLCPlaybackService sharedInstance];
    NSInteger currentTitle = [vpc indexOfCurrentTitle];
    if (currentTitle < [vpc numberOfTitles]) {
        NSDictionary *title = [vpc titleDescriptionsDictAtIndex:currentTitle];
        if ([[title objectForKey:VLCTitleDescriptionIsMenu] boolValue]) {
            [vpc performNavigationAction:VLCMediaPlaybackNavigationActionDown];
            return;
        }
    }

    if (self.transportBar.scrubbing) {
        return;
    }
    // TODO: configure with player info
    VLCPlaybackInfoTVViewController *infoViewController = self.infoViewController;

    // prevent repeated presentation when users repeatedly and quickly press the arrow button
    if (infoViewController.isBeingPresented) {
        return;
    }
    infoViewController.transitioningDelegate = self;
    [self presentViewController:infoViewController animated:YES completion:nil];
    [self animatePlaybackControlsToVisibility:NO];
}

- (void)handleIRPressUp
{
    VLCPlaybackService *vpc = [VLCPlaybackService sharedInstance];
    NSInteger currentTitle = [vpc indexOfCurrentTitle];
    if (currentTitle < [vpc numberOfTitles]) {
        NSDictionary *title = [vpc titleDescriptionsDictAtIndex:currentTitle];
        if ([[title objectForKey:VLCTitleDescriptionIsMenu] boolValue]) {
            [vpc performNavigationAction:VLCMediaPlaybackNavigationActionUp];
        }
    }
}

- (void)handleIRPressLeft
{
    VLCPlaybackService *vpc = [VLCPlaybackService sharedInstance];
    NSInteger currentTitle = [vpc indexOfCurrentTitle];
    if (currentTitle < [vpc numberOfTitles]) {
        NSDictionary *title = [vpc titleDescriptionsDictAtIndex:currentTitle];
        if ([[title objectForKey:VLCTitleDescriptionIsMenu] boolValue]) {
            [vpc performNavigationAction:VLCMediaPlaybackNavigationActionLeft];
            return;
        }
    }

    [self showPlaybackControlsIfNeededForUserInteraction];

    [self jumpBackward];
}

- (void)handleIRPressRight
{
    VLCPlaybackService *vpc = [VLCPlaybackService sharedInstance];
    NSInteger currentTitle = [vpc indexOfCurrentTitle];
    if (currentTitle < [vpc numberOfTitles]) {
        NSDictionary *title = [vpc titleDescriptionsDictAtIndex:currentTitle];
        if ([[title objectForKey:VLCTitleDescriptionIsMenu] boolValue]) {
            [vpc performNavigationAction:VLCMediaPlaybackNavigationActionRight];
            return;
        }
    }

    [self showPlaybackControlsIfNeededForUserInteraction];

    [self jumpForward];
}

- (void)handleRightLongPress:(UILongPressGestureRecognizer *)recognizer
{
    VLCPlaybackService *vpc = [VLCPlaybackService sharedInstance];

    if (!vpc.isPlaying || !self.isSeekable || recognizer.state == UIGestureRecognizerStateEnded) {
        return;
    }

    [self showPlaybackControlsIfNeededForUserInteraction];

    [self scanForwardNext];
}

- (void)handleLeftLongPress:(UILongPressGestureRecognizer *)recognizer
{
    VLCPlaybackService *vpc = [VLCPlaybackService sharedInstance];

    if (!vpc.isPlaying || !self.isSeekable || recognizer.state == UIGestureRecognizerStateEnded) {
        return;
    }

    if (_scanState == VLCPlayerScanStateNone) {
        return;
    }

    [self showPlaybackControlsIfNeededForUserInteraction];

    [self scanForwardPrevious];
}

- (void)updateProjection:(VLCSiriRemoteGestureRecognizer *)recognizer
{
    CGPoint newLocationInView = [recognizer locationInView:self.view];

    CGFloat diffX = newLocationInView.x - self.projectionLocation.x;
    CGFloat diffY = newLocationInView.y - self.projectionLocation.y;
    self.projectionLocation = newLocationInView;

    CGSize screenPixelSize = CGSizeMake([UIScreen mainScreen].bounds.size.width, [UIScreen mainScreen].bounds.size.height);

    CGFloat diffYaw = 85 * -diffX / screenPixelSize.width;
    CGFloat diffPitch = 85 * -diffY / screenPixelSize.width;

    [self applyYaw:diffYaw pitch:diffPitch];
}

- (void)applyYaw:(CGFloat)yaw pitch:(CGFloat)pitch
{
    self.yaw += yaw;
    self.pitch = self.pitch  + MIN(MAX(pitch, -90), 90);

    [self setPitch: self.pitch + pitch];

    VLCPlaybackService *vpc = [VLCPlaybackService sharedInstance];
    [vpc updateViewpoint:self.yaw pitch:self.pitch roll:0 fov:85 absolute:YES];
}

- (void)handleSiriRemote:(VLCSiriRemoteGestureRecognizer *)recognizer
{
    VLCPlaybackService *vpc = [VLCPlaybackService sharedInstance];
    NSInteger currentTitle = [vpc indexOfCurrentTitle];
    if (currentTitle < [vpc numberOfTitles]) {
        NSDictionary *title = [vpc titleDescriptionsDictAtIndex:currentTitle];
        if ([[title objectForKey:VLCTitleDescriptionIsMenu] boolValue]) {
            switch (recognizer.state) {
                case UIGestureRecognizerStateBegan:
                case UIGestureRecognizerStateChanged:
                    if (recognizer.isLongPress) {
                        [vpc performNavigationAction:VLCMediaPlaybackNavigationActionActivate];
                        break;
                    }
                    break;
                case UIGestureRecognizerStateEnded:
                    if (recognizer.isClick && !recognizer.isLongPress) {
                        [vpc performNavigationAction:VLCMediaPlaybackNavigationActionActivate];
                    } else {
                        switch (recognizer.touchLocation) {
                            case VLCSiriRemoteTouchLocationLeft:
                                [vpc performNavigationAction:VLCMediaPlaybackNavigationActionLeft];
                                break;
                            case VLCSiriRemoteTouchLocationRight:
                                [vpc performNavigationAction:VLCMediaPlaybackNavigationActionRight];
                                break;
                            case VLCSiriRemoteTouchLocationUp:
                                [vpc performNavigationAction:VLCMediaPlaybackNavigationActionUp];
                                break;
                            case VLCSiriRemoteTouchLocationDown:
                                [vpc performNavigationAction:VLCMediaPlaybackNavigationActionDown];
                                break;
                            case VLCSiriRemoteTouchLocationUnknown:
                                break;
                        }
                    }
                    break;
                default:
                    break;
            }
            return;
        }
    }


    [self showPlaybackControlsIfNeededForUserInteraction];

    VLCTransportBarHint hint = self.transportBar.hint;
    switch (recognizer.state) {
        case UIGestureRecognizerStateBegan:
            if ([[VLCPlaybackService sharedInstance] currentMediaIs360Video]) {
                _projectionLocation = [recognizer locationInView:self.view];
                break;
            }
        case UIGestureRecognizerStateChanged:
            if (![[VLCPlaybackService sharedInstance] currentMediaIs360Video]) {
                if (recognizer.isLongPress) {
                    if (!self.isSeekable && recognizer.touchLocation == VLCSiriRemoteTouchLocationRight) {
                        [self setScanState:VLCPlayerScanStateForward2];
                        return;
                    }
                } else {
                    if (self.canJump) {
                        switch (recognizer.touchLocation) {
                            case VLCSiriRemoteTouchLocationLeft:
                                hint = VLCTransportBarHintJumpBackward10;
                                break;
                            case VLCSiriRemoteTouchLocationRight:
                                hint = VLCTransportBarHintJumpForward10;
                                break;
                            default:
                                hint = VLCTransportBarHintNone;
                                break;
                        }
                    } else {
                        hint = VLCTransportBarHintNone;
                    }
                }
            }
            break;
        case UIGestureRecognizerStateEnded:
            if (![[VLCPlaybackService sharedInstance] currentMediaIs360Video]) {
                if (recognizer.isClick && !recognizer.isLongPress) {
                    [self handleSiriPressUpAtLocation:recognizer.touchLocation];
                }
                [self setScanState:VLCPlayerScanStateNone];
            }
            break;
        case UIGestureRecognizerStateCancelled:
            if (![[VLCPlaybackService sharedInstance] currentMediaIs360Video]) {
                hint = VLCTransportBarHintNone;
                [self setScanState:VLCPlayerScanStateNone];
            }
            break;
        default:
            break;
    }

    if (!self.transportBar.isScrubbing) {
        [self updateProjection:recognizer];
    }

    self.transportBar.hint = self.isSeekable ? hint : VLCPlayerScanStateNone;
}

- (void)handleSiriPressUpAtLocation:(VLCSiriRemoteTouchLocation)location
{
    BOOL canJump = [self canJump];
    switch (location) {
        case VLCSiriRemoteTouchLocationLeft:
            if (canJump && self.isSeekable) {
                [self jumpBackward];
            }
            break;
        case VLCSiriRemoteTouchLocationRight:
            if (canJump && self.isSeekable) {
                [self jumpForward];
            }
            break;
        default:
            [self selectButtonPressed];
            break;
    }
}

#pragma mark -
static const NSInteger VLCJumpInterval = 10000; // 10 seconds
- (void)jumpForward
{
    NSAssert(self.isSeekable, @"Tried to seek while not media is not seekable.");

    VLCPlaybackService *vpc = [VLCPlaybackService sharedInstance];

    if (vpc.isPlaying) {
        [self jumpInterval:VLCJumpInterval];
    } else {
        [self scrubbingJumpInterval:VLCJumpInterval];
    }
}
- (void)jumpBackward
{
    NSAssert(self.isSeekable, @"Tried to seek while not media is not seekable.");

    VLCPlaybackService *vpc = [VLCPlaybackService sharedInstance];

    if (vpc.isPlaying) {
        [self jumpInterval:-VLCJumpInterval];
    } else {
        [self scrubbingJumpInterval:-VLCJumpInterval];
    }
}

- (void)jumpInterval:(NSInteger)interval
{
    NSAssert(self.isSeekable, @"Tried to seek while not media is not seekable.");

    NSInteger duration = [VLCPlaybackService sharedInstance].mediaDuration;
    if (duration==0) {
        return;
    }
    VLCPlaybackService *vpc = [VLCPlaybackService sharedInstance];

    CGFloat intervalFraction = ((CGFloat)interval)/((CGFloat)duration);
    CGFloat currentFraction = vpc.playbackPosition;
    currentFraction += intervalFraction;
    vpc.playbackPosition = currentFraction;
}

- (void)scrubbingJumpInterval:(NSInteger)interval
{
    NSAssert(self.isSeekable, @"Tried to seek while not media is not seekable.");

    NSInteger duration = [VLCPlaybackService sharedInstance].mediaDuration;
    if (duration==0) {
        return;
    }
    CGFloat intervalFraction = ((CGFloat)interval)/((CGFloat)duration);
    VLCTransportBar *bar = self.transportBar;
    bar.scrubbing = YES;
    CGFloat currentFraction = bar.scrubbingFraction;
    currentFraction += intervalFraction;
    bar.scrubbingFraction = currentFraction;
    [self updateTimeLabelsForScrubbingFraction:currentFraction];
}

- (void)scanForwardNext
{
    NSAssert(self.isSeekable, @"Tried to seek while not media is not seekable.");

    VLCPlayerScanState nextState = self.scanState;
    switch (self.scanState) {
        case VLCPlayerScanStateNone:
            nextState = VLCPlayerScanStateForward2;
            break;
        case VLCPlayerScanStateForward2:
            nextState = VLCPlayerScanStateForward4;
            break;
        case VLCPlayerScanStateForward4:
            return;
        default:
            return;
    }
    [self setScanState:nextState];
}

- (void)scanForwardPrevious
{
    NSAssert(self.isSeekable, @"Tried to seek while not media is not seekable.");

    VLCPlayerScanState nextState = self.scanState;
    switch (self.scanState) {
        case VLCPlayerScanStateNone:
            return;
        case VLCPlayerScanStateForward2:
            nextState = VLCPlayerScanStateNone;
            break;
        case VLCPlayerScanStateForward4:
            nextState = VLCPlayerScanStateForward2;
            break;
        default:
            return;
    }
    [self setScanState:nextState];
}


- (void)setScanState:(VLCPlayerScanState)scanState
{
    if (_scanState == scanState) {
        return;
    }

    NSAssert(self.isSeekable || scanState == VLCPlayerScanStateNone, @"Tried to seek while media not seekable.");

    if (_scanState == VLCPlayerScanStateNone) {
        self.scanSavedPlaybackRate = @([VLCPlaybackService sharedInstance].playbackRate);
    }
    _scanState = scanState;
    float rate = 1.0;
    VLCTransportBarHint hint = VLCTransportBarHintNone;
    switch (scanState) {
        case VLCPlayerScanStateForward2:
            rate = 2.0;
            hint = VLCTransportBarHintScanForward;
            break;
        case VLCPlayerScanStateForward4:
            rate = 4.0;
            hint = VLCTransportBarHintScanForward;
            break;

        case VLCPlayerScanStateNone:
        default:
            rate = self.scanSavedPlaybackRate.floatValue ?: 1.0;
            hint = VLCTransportBarHintNone;
            self.scanSavedPlaybackRate = nil;
            break;
    }

    [VLCPlaybackService sharedInstance].playbackRate = rate;
    [self.transportBar setHint:hint];
}

- (BOOL)isSeekable
{
    return [[VLCPlaybackService sharedInstance] isSeekable];
}

- (BOOL)canJump
{
    // to match the AVPlayerViewController behavior only allow jumping when playing.
    return [VLCPlaybackService sharedInstance].isPlaying;
}
- (BOOL)canScrub
{
    // to match the AVPlayerViewController behavior only allow scrubbing when paused.
    return ![VLCPlaybackService sharedInstance].isPlaying;
}

#pragma mark -

- (void)updateTimeLabelsForScrubbingFraction:(CGFloat)scrubbingFraction
{
    VLCTransportBar *bar = self.transportBar;
    VLCPlaybackService *vpc = [VLCPlaybackService sharedInstance];
    // MAX 1, _ is ugly hack to prevent --:-- instead of 00:00
    int scrubbingTimeInt = MAX(1,vpc.mediaDuration*scrubbingFraction);
    VLCTime *scrubbingTime = [VLCTime timeWithInt:scrubbingTimeInt];
    bar.markerTimeLabel.text = [scrubbingTime stringValue];
    VLCTime *remainingTime = [VLCTime timeWithInt:-(int)(vpc.mediaDuration-scrubbingTime.intValue)];
    bar.remainingTimeLabel.text = [remainingTime stringValue];
}

- (void)startScrubbing
{
    NSAssert(self.isSeekable, @"Tried to seek while not media is not seekable.");

    VLCPlaybackService *vpc = [VLCPlaybackService sharedInstance];
    self.transportBar.scrubbing = YES;
    [self updateDimmingView];
    if (vpc.isPlaying) {
        [vpc playPause];
    }
}
- (void)stopScrubbing
{
    self.transportBar.scrubbing = NO;
    [self updateDimmingView];
    VLCPlaybackService *vpc = [VLCPlaybackService sharedInstance];
    [vpc playPause];
}

- (void)updateDimmingView
{
    BOOL shouldBeVisible = self.transportBar.scrubbing;
    BOOL isVisible = self.dimmingView.alpha == 1.0;
    if (shouldBeVisible != isVisible) {
        [UIView animateWithDuration:0.3 animations:^{
            self.dimmingView.alpha = shouldBeVisible ? 1.0 : 0.0;
        }];
    }
}

- (void)updateActivityIndicatorForState:(VLCMediaPlayerState)state {
    if (self.playbackUIShouldHide) {
        return;
    }
    UIActivityIndicatorView *indicator = self.activityIndicator;
    switch (state) {
        case VLCMediaPlayerStateBuffering:
            if (!indicator.isAnimating) {
                self.activityIndicator.alpha = 1.0;
                [self.activityIndicator startAnimating];
            }
            break;
        default:
            if (indicator.isAnimating) {
                [self.activityIndicator stopAnimating];
                self.activityIndicator.alpha = 0.0;
            }
            break;
    }
}

- (void)disableIdleTimer {
    if (self.disabledIdleTimer) return;

    // we should not call disableIdleTimer multiple times and ensure
    // disable/enable calls are synced.
    VLCActivityManager *manager = [VLCActivityManager defaultManager];
    [manager disableIdleTimer];
    self.disabledIdleTimer = YES;
}

- (void)enableIdleTimer {
    if (!self.disabledIdleTimer) return;

    // we should not call activateidleTimer multiple times and ensure
    VLCActivityManager *manager = [VLCActivityManager defaultManager];
    [manager activateIdleTimer];
    self.disabledIdleTimer = NO;
}

- (void)updateThumbnailImageViewsWith:(UIImage *)artworkImage
{
    if (artworkImage == nil && !self.playbackUIShouldHide) {
        artworkImage = [UIImage imageNamed:@"about-app-icon"];
    }

    self.audioArtworkImageView.image = artworkImage;
    self.audioLargeBackgroundImageView.image = artworkImage;
}

#pragma mark - PlaybackControls

- (void)fireHidePlaybackControlsIfNotPlayingTimer:(NSTimer *)timer
{
    BOOL playing = [[VLCPlaybackService sharedInstance] isPlaying];
    if (playing) {
        [self animatePlaybackControlsToVisibility:NO];
    }
}
- (void)showPlaybackControlsIfNeededForUserInteraction
{
    VLCPlaybackService *vpc = [VLCPlaybackService sharedInstance];
    NSInteger currentTitle = [vpc indexOfCurrentTitle];
    if (currentTitle < [vpc numberOfTitles]) {
        NSDictionary *title = [vpc titleDescriptionsDictAtIndex:currentTitle];
        if ([[title objectForKey:VLCTitleDescriptionIsMenu] boolValue]) {
            return;
        }
    }

    if (self.bottomOverlayView.alpha == 0.0) {
        [self animatePlaybackControlsToVisibility:YES];

        // We need an additional update here because in some cases (e.g. when the playback was
        // paused or started buffering), the transport bar is only updated when it is visible
        // and if the playback is interrupted, no updates of the transport bar are triggered.
        [self updateTransportBarPosition];
    }
    [self hidePlaybackControlsIfNeededAfterDelay];
}
- (void)hidePlaybackControlsIfNeededAfterDelay
{
    self.hidePlaybackControlsViewAfterDelayTimer = [NSTimer scheduledTimerWithTimeInterval:.75
                                                                                     target:self
                                                                                   selector:@selector(fireHidePlaybackControlsIfNotPlayingTimer:)
                                                                                   userInfo:nil repeats:NO];
}


- (void)animatePlaybackControlsToVisibility:(BOOL)visible
{
    NSTimeInterval duration = visible ? 0.3 : 1.0;

    CGFloat alpha = visible ? 1.0 : 0.0;
    [UIView animateWithDuration:duration
                     animations:^{
        self.bottomOverlayView.alpha = alpha;
    }];
}


#pragma mark - Properties
- (void)setHidePlaybackControlsViewAfterDelayTimer:(NSTimer *)hidePlaybackControlsViewAfterDelayTimer {
    [_hidePlaybackControlsViewAfterDelayTimer invalidate];
    _hidePlaybackControlsViewAfterDelayTimer = hidePlaybackControlsViewAfterDelayTimer;
}

- (VLCPlaybackInfoTVViewController *)infoViewController
{
    if (!_infoViewController) {
        _infoViewController = [[VLCPlaybackInfoTVViewController alloc] initWithNibName:nil bundle:nil];
    }
    return _infoViewController;
}



#pragma mark - playback controller delegation

- (void)prepareForMediaPlayback:(VLCPlaybackService *)controller
{
    self.audioView.hidden = YES;
}

- (void)playbackDidStop
{
    [self dismissViewControllerAnimated:YES completion:nil];
}

- (void)mediaPlayerStateChanged:(VLCMediaPlayerState)currentState
                      isPlaying:(BOOL)isPlaying
currentMediaHasTrackToChooseFrom:(BOOL)currentMediaHasTrackToChooseFrom
        currentMediaHasChapters:(BOOL)currentMediaHasChapters
             forPlaybackService:(VLCPlaybackService *)playbackService
{

    [self updateActivityIndicatorForState:currentState];

    if (playbackService.isPlaying) {
        // we sometimes don't set the vout correctly if playback stops and restarts without dismising and redisplaying the VC
        // hence, manually reset the vout container here if it doesn't have sufficient children
        if (self.movieView.subviews.count < 2) {
            playbackService.videoOutputView = self.movieView;
        }

        if (!self.bufferingLabel.hidden) {
            [UIView animateWithDuration:.3 animations:^{
                self.bufferingLabel.hidden = YES;
            }];
        }

        [self disableIdleTimer];
    } else {
        [self enableIdleTimer];
    }
}

- (void)displayMetadataForPlaybackService:(VLCPlaybackService *)playbackService
                                 metadata:(VLCMetaData *)metadata
{
    NSString *title = metadata.title;
    NSString *artist = metadata.artist;
    NSString *albumName = metadata.albumName;
    self.titleLabel.text = title;
    if (metadata.isAudioOnly) {
        self.audioDescriptionTextView.hidden = YES;
        [self stopAudioDescriptionAnimation];

        if (artist != nil && albumName != nil) {
            [UIView animateWithDuration:.3 animations:^{
                self.audioArtistLabel.text = artist;
                self.audioArtistLabel.hidden = NO;
                self.audioAlbumNameLabel.text = albumName;
                self.audioAlbumNameLabel.hidden = NO;
            }];
        } else if (artist != nil) {
            [UIView animateWithDuration:.3 animations:^{
                self.audioArtistLabel.text = artist;
                self.audioArtistLabel.hidden = NO;
                self.audioAlbumNameLabel.hidden = YES;
            }];
        } else if (title != nil) {
            NSRange deviderRange = [title rangeOfString:@" - "];
            if (deviderRange.length != 0) { // for radio stations, all we have is "ARTIST - TITLE"
                artist = [title substringToIndex:deviderRange.location];
                title = [title substringFromIndex:deviderRange.location + deviderRange.length];
            }
            [UIView animateWithDuration:.3 animations:^{
                self.audioArtistLabel.text = artist;
                self.audioArtistLabel.hidden = NO;
                self.audioAlbumNameLabel.hidden = YES;
            }];
        }

        UIImage *artworkImage = metadata.artworkImage;

        if ((![self.lastArtist isEqualToString:artist]) ||
            (artworkImage != nil && self.audioArtworkImageView.image != artworkImage) ||
            playbackService.mediaPlayerState == VLCMediaPlayerStateESAdded) {
            dispatch_async(dispatch_get_main_queue(), ^{
                [self updateThumbnailImageViewsWith:artworkImage];
            });
        }

        self.lastArtist = artist;
        self.audioTitleLabel.text = title;
        self.audioTitleLabel.hidden = NO;

        [UIView animateWithDuration:0.3 animations:^{
            self.audioView.hidden = NO;
        }];
    } else if (!self.audioView.hidden) {
        self.audioView.hidden = YES;
        self.audioArtworkImageView.image = nil;
        [self.audioLargeBackgroundImageView stopAnimating];
    }
}

#pragma mark -

- (void)updateTransportBarPosition
{
    VLCPlaybackService *controller = [VLCPlaybackService sharedInstance];
    VLCTransportBar *transportBar = self.transportBar;
    transportBar.remainingTimeLabel.text = [[controller remainingTime] stringValue];
    transportBar.markerTimeLabel.text = [[controller playedTime] stringValue];
    transportBar.playbackFraction = controller.playbackPosition;
}

- (void)playbackPositionUpdated:(VLCPlaybackService *)controller
{
    // FIXME: hard coded state since the state in mediaPlayer is incorrectly still buffering
    [self updateActivityIndicatorForState:VLCMediaPlayerStatePlaying];

    if (self.bottomOverlayView.alpha != 0.0) {
        [self updateTransportBarPosition];
    }
}

#pragma mark - gesture recognizer delegate

- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gestureRecognizer {
    if ([gestureRecognizer.allowedPressTypes containsObject:@(UIPressTypeMenu)]) {
        return self.transportBar.scrubbing;
    }
    return YES;
}
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gestureRecognizer shouldRecognizeSimultaneouslyWithGestureRecognizer:(UIGestureRecognizer *)otherGestureRecognizer
{
    return [self.simultaneousGestureRecognizers containsObject:gestureRecognizer];
}

- (void)scrollAudioDescriptionAnimationToTop
{
    [self stopAudioDescriptionAnimation];
    [self.audioDescriptionTextView setContentOffset:CGPointZero animated:YES];
    [self startAudioDescriptionAnimation];
}

- (void)startAudioDescriptionAnimation
{
    [self.audioDescriptionScrollTimer invalidate];
    self.audioDescriptionScrollTimer = [NSTimer scheduledTimerWithTimeInterval:2.0
                                                                        target:self
                                                                      selector:@selector(animateAudioDescription)
                                                                      userInfo:nil repeats:NO];
}

- (void)stopAudioDescriptionAnimation
{
    [self.audioDescriptionScrollTimer invalidate];
    self.audioDescriptionScrollTimer = nil;
    [self.displayLink invalidate];
    self.displayLink = nil;
}

- (void)animateAudioDescription
{
    [self.displayLink invalidate];
    self.displayLink = [CADisplayLink displayLinkWithTarget:self selector:@selector(displayLinkTriggered:)];
    [self.displayLink addToRunLoop:[NSRunLoop mainRunLoop] forMode:NSDefaultRunLoopMode];
}

- (void)displayLinkTriggered:(CADisplayLink*)link
{
    UIScrollView *scrollView = self.audioDescriptionTextView;
    CGFloat viewHeight = CGRectGetHeight(scrollView.frame);
    CGFloat maxOffsetY = scrollView.contentSize.height - viewHeight;

    CFTimeInterval secondsPerPage = 8.0;
    CGFloat offset = link.duration/secondsPerPage * viewHeight;

    CGFloat newYOffset = scrollView.contentOffset.y + offset;

    if (newYOffset > maxOffsetY+viewHeight) {
        scrollView.contentOffset = CGPointMake(0, -viewHeight);
    } else {
        scrollView.contentOffset = CGPointMake(0, newYOffset);
    }
}

@end


@implementation VLCFullscreenMovieTVViewController (UIViewControllerTransitioningDelegate)

- (id<UIViewControllerAnimatedTransitioning>)animationControllerForPresentedController:(UIViewController *)presented presentingController:(UIViewController *)presenting sourceController:(UIViewController *)source
{
    return [[VLCPlaybackInfoTVTransitioningAnimator alloc] init];
}
- (id<UIViewControllerAnimatedTransitioning>)animationControllerForDismissedController:(UIViewController *)dismissed
{
    return [[VLCPlaybackInfoTVTransitioningAnimator alloc] init];
}
@end
