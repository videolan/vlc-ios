/*****************************************************************************
 * SettingsSection.swift
 * VLC for iOS
 *****************************************************************************
 * Copyright (c) 2020-2026 VideoLAN. All rights reserved.
 *
 * Authors: Swapnanil Dhol <swapnanildhol # gmail.com>
 *          Soomin Lee < bubu@mikan.io >
 *          Edgar Fouillet <vlc # edgar.fouillet.eu>
 *          Diogo Simao Marques <dogo@videolabs.io>
 *          Felix Paul Kühne <fkuehne # videolan.org>
 *          Eshan Singh <eeeshan789@icloud.com>
 *          Pratik Ray <raypratik365@gmail.com>
 *
 * Refer to the COPYING file of the official project for license.
 *****************************************************************************/

import Foundation
import LocalAuthentication

// MARK: - SettingsItem

struct SettingsItem: Equatable {
    let title: String
    let subtitle: String?
    let action: Action
    let isEnabled: Bool
    let isTitleEmphasized: Bool

    @available(*, deprecated, message: "access from self.action")
    var preferenceKey: String? {
        switch action {
        case let .toggle(toggle):
            return toggle.preferenceKey
        case let .showMenu(_, preferenceKey, _):
            return preferenceKey
        default:
            return nil
        }
    }

    init(title: String, subtitle: String?, action: Action, isEnabled: Bool = true, isTitleEmphasized: Bool = false) {
        self.title = Localizer.localizedTitle(key: title)
        self.subtitle = subtitle.flatMap(Localizer.localizedTitle(key:))
        self.action = action
        self.isEnabled = isEnabled
        self.isTitleEmphasized = isTitleEmphasized
    }

    static func toggle(title: String, subtitle: String? = nil, preferenceKey: String, isEnabled: Bool = true) -> Self {
        return Self(title: title, subtitle: subtitle, action: .toggle(Toggle(preferenceKey: preferenceKey)), isEnabled: isEnabled)
    }

    enum Action: Equatable {
        case isLoading
        case toggle(Toggle)
        case showMenu(title: String, preferenceKey: String, hasInfo: Bool)
        case openPrivacySettings
        case forceRescanAlert
        case exportMediaLibrary
        case exportSettings
        case displayResetAlert
        case syncMediaLibraryAlert
        case transfers
    }

    final class Toggle: Equatable {
        typealias Observer = (Bool) -> Void

        let preferenceKey: String

        var isOn: Bool {
            UserDefaults.standard.bool(forKey: preferenceKey)
        }

        private var observers: [Int: Observer] = [:]
        private var isNotifyingObservers: Bool = false
        private static let lock = NSLock()
        private static var _lastId: Int = 0
        private static var lastId: Int {
            get { lock.withLock { _lastId } }
            set { lock.withLock { _lastId = newValue } }
        }

        init(preferenceKey: String) {
            self.preferenceKey = preferenceKey
            NotificationCenter.default.addObserver(self, selector: #selector(didChange), name: UserDefaults.didChangeNotification, object: nil)
        }

        func set(isOn: Bool) {
            UserDefaults.standard.set(isOn, forKey: preferenceKey)
        }

        // does not call out initially.
        func addObserver(_ observer: @escaping Observer) -> Int {
            let id = Self.lastId + 1
            Self.lastId = id
            observers[id] = observer
            return id
        }

        func removeObserver(_ Int: Int) {
            observers.removeValue(forKey: Int)
        }

        @objc private func didChange(_: Notification) {
            notifyObservers()
        }

        private func notifyObservers() {
            precondition(!isNotifyingObservers, "[\(preferenceKey)] updating the toggle switch from an observer is illegal")

            isNotifyingObservers = true

            // copy the keys so we can detect departures
            let keys = observers.keys
            for k in keys {
                // skip observers that have departed as we call out to each
                guard observers.keys.contains(k) else { continue }

                observers[k]!(isOn)
            }

            isNotifyingObservers = false
        }

        static func == (lhs: SettingsItem.Toggle, rhs: SettingsItem.Toggle) -> Bool {
            lhs.preferenceKey == rhs.preferenceKey
        }
    }
}

// MARK: - SettingsSection

struct SettingsSection: Equatable {
    let title: String?
    let items: [SettingsItem]

    var isEmpty: Bool {
        items.isEmpty
    }

    init(title: String? = nil, items: [SettingsItem]) {
        self.title = title.flatMap(Localizer.localizedTitle(key:))
        self.items = items
    }

    static func sections(isLabActivated: Bool, isBackingUp: Bool, isForwardBackwardEqual: Bool, isTapSwipeEqual: Bool) -> [SettingsSection] {
        [
            AppearanceOptions.section(),
            PlaybackOptions.section(),
            PrivacyOptions.section(),
            GestureControlOptions.section(isForwardBackwardEqual: isForwardBackwardEqual, isTapSwipeEqual: isTapSwipeEqual),
            VideoOptions.section(),
            SubtitlesOptions.section(),
            AudioOptions.section(),
            PodcastOptions.section(),
            CastingOptions.section(),
            MediaLibraryOptions.section(isBackingUp: isBackingUp),
            NetworkOptions.section(),
            Accessibility.section(),
            Lab.section(isLabActivated: isLabActivated),
            WatchOS.section(),
            Reset.section(),
        ].compactMap { $0 }
    }
}

// MARK: - AppearanceOptions

enum AppearanceOptions {
    static var appearance: SettingsItem {
        let k = kVLCSettingAppTheme
        return .init(title: "SETTINGS_DARKTHEME",
                     subtitle: Localizer.getSubtitle(for: k),
                     action: .showMenu(title: "SETTINGS_DARKTHEME", preferenceKey: k, hasInfo: false))
    }

    static var blackTheme: SettingsItem {
        .toggle(title: "SETTINGS_THEME_BLACK",
                subtitle: "SETTINGS_THEME_BLACK_SUBTITLE",
                preferenceKey: kVLCSettingAppThemeBlack,
                isEnabled: UserDefaults.standard.integer(forKey: kVLCSettingAppTheme) != kVLCSettingAppThemeBright)
    }

    static func section() -> SettingsSection? {
        // visionOS uses a standard system appearance and doesn't have light/dark mode.
        #if os(visionOS)
        return nil
        #else
        return .init(title: "SETTINGS_APPEARANCE_TITLE", items: [
            appearance,
            blackTheme,
        ])
        #endif
    }
}

// MARK: - PlaybackOptions

enum PlaybackOptions {
    static var defaultPlaybackSpeed: SettingsItem {
        let k = kVLCSettingPlaybackSpeedDefaultValue
        return .init(title: "SETTINGS_PLAYBACK_SPEED_DEFAULT",
                     subtitle: Localizer.getSubtitle(for: k),
                     action: .showMenu(title: "SETTINGS_PLAYBACK_SPEED_DEFAULT", preferenceKey: k, hasInfo: false))
    }

    static var saveAudioDelay: SettingsItem {
        .toggle(title: "SETTINGS_SAVE_AUDIO_DELAY",
                preferenceKey: kVLCSettingSaveAudioDelay)
    }

    static var continueAudioPlayback: SettingsItem {
        let k = kVLCSettingContinueAudioPlayback
        return .init(title: "SETTINGS_CONTINUE_AUDIO_PLAYBACK",
                     subtitle: Localizer.getSubtitle(for: k),
                     action: .showMenu(title: "SETTINGS_CONTINUE_AUDIO_PLAYBACK", preferenceKey: k, hasInfo: true))
    }

    static var playVideoInFullScreen: SettingsItem {
        .toggle(title: "SETTINGS_VIDEO_FULLSCREEN",
                preferenceKey: kVLCSettingVideoFullscreenPlayback)
    }

    static var continueVideoPlayback: SettingsItem {
        let k = kVLCSettingContinuePlayback
        return .init(title: "SETTINGS_CONTINUE_VIDEO_PLAYBACK",
                     subtitle: Localizer.getSubtitle(for: k),
                     action: .showMenu(title: "SETTINGS_CONTINUE_VIDEO_PLAYBACK", preferenceKey: k, hasInfo: true))
    }

    enum PlayNextItem: CaseIterable {
        case always
        case collectionsOnly
        case playlistsOnly
        case never

        static var current: Self {
            let userDefaults = UserDefaults.standard
            switch (userDefaults.bool(forKey: kVLCAutomaticallyPlayNextItem),
                    userDefaults.bool(forKey: kVLCPlaylistPlayNextItem)) {
            case (true, true): return .always
            case (true, false): return .collectionsOnly
            case (false, true): return .playlistsOnly
            case (false, false): return .never
            }
        }

        var title: String {
            switch self {
            case .always: return NSLocalizedString("SETTINGS_PLAY_ALL_ALWAYS", comment: "")
            case .collectionsOnly: return NSLocalizedString("SETTINGS_PLAY_ALL_COLLECTIONS_ONLY", comment: "")
            case .playlistsOnly: return NSLocalizedString("SETTINGS_PLAY_ALL_PLAYLISTS_ONLY", comment: "")
            case .never: return NSLocalizedString("SETTINGS_PLAY_ALL_NEVER", comment: "")
            }
        }

        func select() {
            let userDefaults = UserDefaults.standard
            userDefaults.set(self == .always || self == .collectionsOnly, forKey: kVLCAutomaticallyPlayNextItem)
            userDefaults.set(self == .always || self == .playlistsOnly, forKey: kVLCPlaylistPlayNextItem)
        }
    }

    static var automaticallyPlayNextItem: SettingsItem {
        let k = kVLCAutomaticallyPlayNextItem
        return .init(title: "SETTINGS_NETWORK_PLAY_ALL",
                     subtitle: PlayNextItem.current.title,
                     action: .showMenu(title: "SETTINGS_NETWORK_PLAY_ALL", preferenceKey: k, hasInfo: false))
    }

    static var enableTextScrollingInMediaList: SettingsItem {
        .toggle(title: "SETTINGS_ENABLE_MEDIA_CELL_TEXT_SCROLLING",
                preferenceKey: kVLCSettingEnableMediaCellTextScrolling)
    }

    static var rememberPlayerState: SettingsItem {
        .toggle(title: "SETTINGS_REMEMBER_PLAYER_STATE",
                preferenceKey: kVLCPlayerShouldRememberState)
    }

    static var restoreLastPlayedMedia: SettingsItem {
        .toggle(title: "SETTINGS_RESTORE_LAST_PLAYED_MEDIA",
                subtitle: "SETTINGS_RESTORE_LAST_PLAYED_MEDIA_SUBTITLE",
                preferenceKey: kVLCRestoreLastPlayedMedia)
    }

    static var enableScrollToCurrentlyPlayingMedia: SettingsItem {
        .toggle(title: "SETTINGS_ENABLE_SCROLL_TO_CURRENTLY_PLAYING_MEDIA",
                subtitle: nil,
                preferenceKey: kVLCSettingEnableScrollToCurrentlyPlayingMedia)
    }

    static func section() -> SettingsSection? {
        .init(title: "SETTINGS_PLAYBACK_TITLE", items: [
            defaultPlaybackSpeed,
            saveAudioDelay,
            continueAudioPlayback,
            playVideoInFullScreen,
            continueVideoPlayback,
            automaticallyPlayNextItem,
            enableTextScrollingInMediaList,
            rememberPlayerState,
            restoreLastPlayedMedia,
            enableScrollToCurrentlyPlayingMedia
        ])
    }
}

// MARK: - PrivacyOptions

enum PrivacyOptions {
    static var passcodeLock: SettingsItem {
        .toggle(title: "SETTINGS_PASSCODE_LOCK",
                subtitle: "SETTINGS_PASSCODE_LOCK_SUBTITLE",
                preferenceKey: kVLCSettingPasscodeOnKey)
    }

    static var enableBiometrics: SettingsItem? {
        let authContext = LAContext()

        if authContext.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil) {
            let isEnabled: Bool = UserDefaults.standard.bool(forKey: kVLCSettingPasscodeOnKey)

            switch authContext.biometryType {
            case .touchID:
                return .toggle(title: "SETTINGS_PASSCODE_LOCK_ALLOWTOUCHID",
                               subtitle: nil,
                               preferenceKey: kVLCSettingPasscodeEnableBiometricAuth,
                               isEnabled: isEnabled)
            case .faceID:
                return .toggle(title: "SETTINGS_PASSCODE_LOCK_ALLOWFACEID",
                               subtitle: nil,
                               preferenceKey: kVLCSettingPasscodeEnableBiometricAuth,
                               isEnabled: isEnabled)
            case .opticID:
                return .toggle(title: "SETTINGS_PASSCODE_LOCK_ALLOWOPTICID",
                               subtitle: nil,
                               preferenceKey: kVLCSettingPasscodeEnableBiometricAuth,
                               isEnabled: isEnabled)
            case .none:
                fallthrough
            @unknown default:
                return nil
            }
        }

        return nil
    }

    static var hideLibraryInFilesApp: SettingsItem {
        .toggle(title: "SETTINGS_HIDE_LIBRARY_IN_FILES_APP",
                subtitle: "SETTINGS_HIDE_LIBRARY_IN_FILES_APP_SUBTITLE",
                preferenceKey: kVLCSettingHideLibraryInFilesApp)
    }

    static var parentalControl: SettingsItem {
        .toggle(title: "SETTINGS_PARENTAL_CONTROL",
                subtitle: "SETTINGS_PARENTAL_CONTROL_SUBTITLE",
                preferenceKey: kVLCSettingParentalControl)
    }

    static var openPrivacySettings: SettingsItem {
        .init(title: "SETTINGS_PRIVACY_SUBTITLE",
              subtitle: nil,
              action: .openPrivacySettings)
    }

    static func section() -> SettingsSection? {
        var items: [SettingsItem?] = [
            passcodeLock,
            enableBiometrics,
            hideLibraryInFilesApp,
            parentalControl,
        ]

        #if os(iOS)
        items.append(openPrivacySettings)
        #endif

        return .init(title: "SETTINGS_PRIVACY_TITLE", items: items.compactMap { $0 })
    }
}

// MARK: - GestureControlOptions

enum GestureControlOptions {
    static var swipeUpDownForVolume: SettingsItem {
        .toggle(title: "SETTINGS_GESTURES_VOLUME",
                preferenceKey: kVLCSettingVolumeGesture)
    }

    static var twoFingerTap: SettingsItem {
        .toggle(title: "SETTINGS_GESTURES_PLAYPAUSE",
                preferenceKey: kVLCSettingPlayPauseGesture)
    }

    static var swipeUpDownForBrightness: SettingsItem {
        .toggle(title: "SETTINGS_GESTURES_BRIGHTNESS",
                preferenceKey: kVLCSettingBrightnessGesture)
    }

    static var swipeRightLeftToSeek: SettingsItem {
        .toggle(title: "SETTINGS_GESTURES_SEEK",
                preferenceKey: kVLCSettingSeekGesture)
    }

    static var pinchToClose: SettingsItem {
        .toggle(title: "SETTINGS_GESTURES_CLOSE",
                preferenceKey: kVLCSettingCloseGesture)
    }

    static var forwardBackwardEqual: SettingsItem {
        .toggle(title: "SETTINGS_GESTURES_FORWARD_BACKWARD_EQUAL",
                preferenceKey: kVLCSettingPlaybackForwardBackwardEqual)
    }

    static var tapSwipeEqual: SettingsItem {
        .toggle(title: "SETTINGS_GESTURES_TAP_SWIPE_EQUAL",
                preferenceKey: kVLCSettingPlaybackTapSwipeEqual)
    }

    static var forwardSkipLength: SettingsItem {
        let k = kVLCSettingPlaybackForwardSkipLength
        return .init(title: dynamicForwardSkipDescription(),
                     subtitle: Localizer.getSubtitle(for: k),
                     action: .showMenu(title: dynamicForwardSkipDescription(), preferenceKey: k, hasInfo: false))
    }

    static var backwardSkipLength: SettingsItem {
        let k = kVLCSettingPlaybackBackwardSkipLength
        return .init(title: dynamicBackwardSkipDescription(),
                     subtitle: Localizer.getSubtitle(for: k),
                     action: .showMenu(title: dynamicBackwardSkipDescription(), preferenceKey: k, hasInfo: false))
    }

    static var forwardSkipLengthSwipe: SettingsItem {
        let k = kVLCSettingPlaybackForwardSkipLengthSwipe
        return .init(title: dynamicForwardSwipeDescription(),
                     subtitle: Localizer.getSubtitle(for: k),
                     action: .showMenu(title: dynamicForwardSwipeDescription(), preferenceKey: k, hasInfo: false))
    }

    static var backwardSkipLengthSwipe: SettingsItem {
        let k = kVLCSettingPlaybackBackwardSkipLengthSwipe
        return .init(title: "SETTINGS_PLAYBACK_SKIP_BACKWARD_SWIPE",
                     subtitle: Localizer.getSubtitle(for: k),
                     action: .showMenu(title: "SETTINGS_PLAYBACK_SKIP_BACKWARD_SWIPE", preferenceKey: k, hasInfo: false))
    }

    static var longTouchToSpeedUp: SettingsItem {
        .toggle(title: "SETINGS_LONG_TOUCH_SPEED_UP",
                preferenceKey: kVLCSettingPlaybackLongTouchSpeedUp)
    }

    static var threeFingerTapSnapshot: SettingsItem {
        .toggle(title: "SETTINGS_GESTURES_SNAPSHOT",
                preferenceKey: kVLCSettingSnapshotGesture)
    }

    static var lockScreenSkip: SettingsItem {
        let k = kVLCSettingPlaybackLockscreenSkip
        return .init(title: "SETTINGS_PLAYBACK_LOCKSCREEN_SKIP",
                     subtitle: Localizer.getSubtitle(for: k),
                     action: .showMenu(title: "SETTINGS_PLAYBACK_LOCKSCREEN_SKIP", preferenceKey: k, hasInfo: false))
    }

    static var externalControlsSkip: SettingsItem {
        let k = kVLCSettingPlaybackRemoteControlSkip
        return .init(title: "SETTINGS_PLAYBACK_EXTERNAL_CONTROLS_SKIP",
                     subtitle: Localizer.getSubtitle(for: k),
                     action: .showMenu(title: "SETTINGS_PLAYBACK_EXTERNAL_CONTROLS_SKIP", preferenceKey: k, hasInfo: false))
    }

    static func section(isForwardBackwardEqual: Bool, isTapSwipeEqual: Bool) -> SettingsSection? {
        .init(title: "SETTINGS_GESTURES", items: [
            swipeUpDownForVolume,
            twoFingerTap,
            swipeUpDownForBrightness,
            swipeRightLeftToSeek,
            pinchToClose,
            forwardBackwardEqual,
            tapSwipeEqual,
            forwardSkipLength,
            isForwardBackwardEqual ? nil : backwardSkipLength,
            isTapSwipeEqual ? nil : forwardSkipLengthSwipe,
            (isTapSwipeEqual || isForwardBackwardEqual) ? nil : backwardSkipLengthSwipe,
            longTouchToSpeedUp,
            threeFingerTapSnapshot,
            lockScreenSkip,
            externalControlsSkip,
        ].compactMap { $0 })
    }

    private static func dynamicForwardSkipDescription() -> String {
        let forwardBackwardEqual = UserDefaults.standard.bool(forKey: kVLCSettingPlaybackForwardBackwardEqual)
        let tapSwipeEqual = UserDefaults.standard.bool(forKey: kVLCSettingPlaybackTapSwipeEqual)

        if forwardBackwardEqual && tapSwipeEqual {
            return "SETTINGS_PLAYBACK_SKIP_GENERIC"
        } else if forwardBackwardEqual && !tapSwipeEqual {
            return "SETTINGS_PLAYBACK_SKIP_TAP"
        } else if !forwardBackwardEqual && !tapSwipeEqual {
            return "SETTINGS_PLAYBACK_SKIP_FORWARD_TAP"
        } else {
            return "SETTINGS_PLAYBACK_SKIP_FORWARD"
        }
    }

    private static func dynamicBackwardSkipDescription() -> String {
        let tapSwipeEqual = UserDefaults.standard.bool(forKey: kVLCSettingPlaybackTapSwipeEqual)

        if tapSwipeEqual {
            return "SETTINGS_PLAYBACK_SKIP_BACKWARD"
        } else {
            return "SETTINGS_PLAYBACK_SKIP_BACKWARD_TAP"
        }
    }

    private static func dynamicForwardSwipeDescription() -> String {
        let forwardBackwardEqual = UserDefaults.standard.bool(forKey: kVLCSettingPlaybackForwardBackwardEqual)

        if forwardBackwardEqual {
            return "SETTINGS_PLAYBACK_SKIP_SWIPE"
        } else {
            return "SETTINGS_PLAYBACK_SKIP_FORWARD_SWIPE"
        }
    }
}

// MARK: - VideoOptions

enum VideoOptions {
    static var deBlockingFilter: SettingsItem {
        let k = kVLCSettingSkipLoopFilter
        return .init(title: "SETTINGS_SKIP_LOOP_FILTER",
                     subtitle: Localizer.getSubtitle(for: k),
                     action: .showMenu(title: "SETTINGS_SKIP_LOOP_FILTER", preferenceKey: k, hasInfo: true))
    }

    static var deInterlace: SettingsItem {
        let k = kVLCSettingDeinterlace
        return .init(title: "SETTINGS_DEINTERLACE",
                     subtitle: Localizer.getSubtitle(for: k),
                     action: .showMenu(title: "SETTINGS_DEINTERLACE", preferenceKey: k, hasInfo: true))
    }

    static var hardwareDecoding: SettingsItem {
        let k = kVLCSettingHardwareDecoding
        return .init(title: "SETTINGS_HWDECODING",
                     subtitle: Localizer.getSubtitle(for: k),
                     action: .showMenu(title: "SETTINGS_HWDECODING", preferenceKey: k, hasInfo: true))
    }

    static var rememberPlayerBrightness: SettingsItem {
        .toggle(title: "SETTINGS_REMEMBER_PLAYER_BRIGHTNESS",
                preferenceKey: kVLCPlayerShouldRememberBrightness)
    }

    static var lockRotation: SettingsItem {
        .toggle(title: "SETTINGS_LOCK_ROTATION",
                preferenceKey: kVLCSettingRotationLock)
    }

    static func section() -> SettingsSection? {
        var options = [deBlockingFilter, deInterlace, hardwareDecoding, rememberPlayerBrightness]

        if UIDevice.current.userInterfaceIdiom == .phone {
            options.append(lockRotation)
        }

        return .init(title: "SETTINGS_VIDEO_TITLE", items: options)
    }
}

// MARK: - SubtitlesOptions

enum SubtitlesOptions {
    static var disableSubtitles: SettingsItem {
        .toggle(title: "SETTINGS_SUBTITLES_DISABLE",
                subtitle: "SETTINGS_SUBTITLES_DISABLE_LONG",
                preferenceKey: kVLCSettingDisableSubtitles)
    }

    static var font: SettingsItem {
        let k = kVLCSettingSubtitlesFont
        return .init(title: "SETTINGS_SUBTITLES_FONT",
                     subtitle: Localizer.getSubtitle(for: k),
                     action: .showMenu(title: "SETTINGS_SUBTITLES_FONT", preferenceKey: k, hasInfo: true))
    }

    static var relativeFontSize: SettingsItem {
        let k = kVLCSettingSubtitlesFontSize
        return .init(title: "SETTINGS_SUBTITLES_FONTSIZE",
                     subtitle: Localizer.getSubtitle(for: k),
                     action: .showMenu(title: "SETTINGS_SUBTITLES_FONTSIZE", preferenceKey: k, hasInfo: true))
    }

    static var useBoldFont: SettingsItem {
        .toggle(title: "SETTINGS_SUBTITLES_BOLDFONT",
                preferenceKey: kVLCSettingSubtitlesBoldFont)
    }

    static var showInBlackBars: SettingsItem {
        .toggle(title: "SETTINGS_SUBTITLES_IN_BLACK_BARS",
                subtitle: "SETTINGS_SUBTITLES_IN_BLACK_BARS_LONG",
                preferenceKey: kVLCSettingSubtitlesInBlackBars)
    }

    static var fontColor: SettingsItem {
        let k = kVLCSettingSubtitlesFontColor
        return .init(title: "SETTINGS_SUBTITLES_FONTCOLOR",
                     subtitle: Localizer.getSubtitle(for: k),
                     action: .showMenu(title: "SETTINGS_SUBTITLES_FONTCOLOR", preferenceKey: k, hasInfo: true))
    }

    static var textEncoding: SettingsItem {
        let k = kVLCSettingTextEncoding
        return .init(title: "SETTINGS_SUBTITLES_TEXT_ENCODING",
                     subtitle: Localizer.getSubtitle(for: k),
                     action: .showMenu(title: "SETTINGS_SUBTITLES_TEXT_ENCODING", preferenceKey: k, hasInfo: true))
    }

    static func section() -> SettingsSection? {
        .init(title: "SETTINGS_SUBTITLES_TITLE", items: [
            disableSubtitles,
            font,
            relativeFontSize,
            useBoldFont,
            fontColor,
            showInBlackBars,
            textEncoding,
        ])
    }
}

// MARK: - CastingOptions

enum CastingOptions {
    static var audioPassThrough: SettingsItem {
        .toggle(title: "SETTINGS_PTCASTING",
                subtitle: "SETTINGS_PTCASTINGLONG",
                preferenceKey: kVLCSettingCastingAudioPassthrough)
    }

    static var conversionQuality: SettingsItem {
        let k = kVLCSettingCastingConversionQuality
        return .init(title: "SETTINGS_CASTING_CONVERSION_QUALITY",
                     subtitle: Localizer.getSubtitle(for: k),
                     action: .showMenu(title: "SETTINGS_CASTING_CONVERSION_QUALITY", preferenceKey: k, hasInfo: false))
    }

    static func section() -> SettingsSection? {
        .init(title: "SETTINGS_CASTING", items: [
            audioPassThrough,
            conversionQuality,
        ])
    }
}

// MARK: - AudioOptions

enum AudioOptions {
    static var preampLevel: SettingsItem {
        let k = kVLCSettingDefaultPreampLevel
        return .init(title: "SETTINGS_AUDIO_PREAMP_LEVEL",
                     subtitle: Localizer.getSubtitle(for: k),
                     action: .showMenu(title: "SETTINGS_AUDIO_PREAMP_LEVEL", preferenceKey: k, hasInfo: false))
    }

    static var timeStretchingAudio: SettingsItem {
        .toggle(title: "SETTINGS_TIME_STRETCH_AUDIO",
                subtitle: "SETTINGS_TIME_STRETCH_AUDIO_LONG",
                preferenceKey: kVLCSettingStretchAudio)
    }

    static var audioPlaybackInBackground: SettingsItem {
        .toggle(title: "SETTINGS_BACKGROUND_AUDIO",
                preferenceKey: kVLCSettingContinueAudioInBackgroundKey)
    }

    static func section() -> SettingsSection? {
        .init(title: "SETTINGS_AUDIO_TITLE", items: [
            preampLevel,
            timeStretchingAudio,
            audioPlaybackInBackground,
        ])
    }
}

// MARK: - PodcastOptions

enum PodcastOptions {
    static var automaticDownloads: SettingsItem {
        .toggle(title: "SETTINGS_PODCASTS_AUTOMATIC_DOWNLOADS",
                subtitle: "SETTINGS_PODCASTS_AUTOMATIC_DOWNLOADS_SUBTITLE",
                preferenceKey: kVLCSettingPodcastAutomaticDownloads)
    }

    static var episodesPerShow: SettingsItem {
        let k = kVLCSettingPodcastEpisodesPerShow
        return .init(title: "SETTINGS_PODCASTS_EPISODES_PER_SHOW",
                     subtitle: Localizer.getSubtitle(for: k),
                     action: .showMenu(title: "SETTINGS_PODCASTS_EPISODES_PER_SHOW", preferenceKey: k, hasInfo: false))
    }

    static func section() -> SettingsSection? {
        .init(title: "SETTINGS_PODCASTS_TITLE", items: [
            automaticDownloads,
            episodesPerShow,
        ])
    }
}

// MARK: - MediaLibraryOptions

enum MediaLibraryOptions {
    static var forceVLCToRescanTheMediaLibrary: SettingsItem {
        .init(title: "SETTINGS_MEDIA_LIBRARY_RESCAN",
              subtitle: nil,
              action: .forceRescanAlert,
              isTitleEmphasized: true)
    }

    static var optimiseItemNamesForDisplay: SettingsItem {
        .toggle(title: "SETTINGS_DECRAPIFY",
                preferenceKey: kVLCSettingsDecrapifyTitles)
    }

    static var disableGrouping: SettingsItem {
        .toggle(title: "SETTINGS_DISABLE_GROUPING",
                preferenceKey: kVLCSettingsDisableGrouping)
    }

    static var showVideoThumbnails: SettingsItem {
        .toggle(title: "SETTINGS_SHOW_THUMBNAILS",
                preferenceKey: kVLCSettingShowThumbnails)
    }

    static var playVideoPreviews: SettingsItem {
        .toggle(title: "SETTINGS_PLAY_VIDEO_PREVIEWS",
                preferenceKey: kVLCSettingPlayVideoPreviews)
    }

    static var showAudioArtworks: SettingsItem {
        .toggle(title: "SETTINGS_SHOW_ARTWORKS",
                preferenceKey: kVLCSettingShowArtworks)
    }

    static var playbackHistory: SettingsItem {
        .toggle(title: "SETTINGS_PLAYBACK_HISTORY",
                preferenceKey: kVLCSettingPlaybackHistory)
    }

    static var includeMediaLibInDeviceBackup: SettingsItem {
        .toggle(title: "SETTINGS_BACKUP_MEDIA_LIBRARY",
                preferenceKey: kVLCSettingBackupMediaLibrary)
    }

    static var includeMediaLibInDeviceBackupWhenBackingUp: SettingsItem {
        .init(title: "SETTINGS_BACKUP_MEDIA_LIBRARY",
              subtitle: nil,
              action: .isLoading)
    }

    static func section(isBackingUp: Bool) -> SettingsSection? {
        var options = [forceVLCToRescanTheMediaLibrary,
                       optimiseItemNamesForDisplay,
                       disableGrouping,
                       showVideoThumbnails,
                       playVideoPreviews,
                       showAudioArtworks,
                       playbackHistory]

        if isBackingUp {
            options.append(includeMediaLibInDeviceBackupWhenBackingUp)
        } else {
            options.append(includeMediaLibInDeviceBackup)
        }

        return .init(title: "SETTINGS_MEDIA_LIBRARY", items: options)
    }
}

// MARK: - NetworkOptions

enum NetworkOptions {
    static var networkCachingLevel: SettingsItem {
        let k = kVLCSettingNetworkCaching
        return .init(title: "SETTINGS_NETWORK_CACHING_TITLE",
                     subtitle: Localizer.getSubtitle(for: k),
                     action: .showMenu(title: "SETTINGS_NETWORK_CACHING_TITLE", preferenceKey: k, hasInfo: true))
    }

    static var ipv6SupportForWiFiSharing: SettingsItem {
        .toggle(title: "SETTINGS_WIFISHARING_IPv6",
                preferenceKey: kVLCSettingWiFiSharingIPv6)
    }

    static var forceSMBv1: SettingsItem {
        .toggle(title: "SETTINGS_FORCE_SMBV1",
                subtitle: "SETTINGS_FORCE_SMBV1_LONG",
                preferenceKey: kVLCForceSMBV1)
    }

    static var rtspctp: SettingsItem {
        .toggle(title: "SETTINGS_RTSP_TCP",
                preferenceKey: kVLCSettingNetworkRTSPTCP)
    }

    static var rtsphttp: SettingsItem {
        .toggle(title: "SETTINGS_RTSP_HTTP",
                preferenceKey: kVLCSettingNetworkRTSPHTTP)
    }

    static func section() -> SettingsSection? {
        .init(title: "SETTINGS_NETWORK", items: [
            networkCachingLevel,
            ipv6SupportForWiFiSharing,
            forceSMBv1,
            rtspctp,
            rtsphttp,
        ])
    }
}

// MARK: - Accessibility

enum Accessibility {
    static var playerControlDuration: SettingsItem {
        let k = kVLCSettingPlayerControlDuration
        return .init(title: "SETTINGS_PLAYER_CONTROL_DURATION",
                     subtitle: Localizer.getSubtitle(for: k),
                     action: .showMenu(title: "SETTINGS_PLAYER_CONTROL_DURATION", preferenceKey: kVLCSettingPlayerControlDuration, hasInfo: false))
    }

    static var pauseWhenShowingControls: SettingsItem {
        .toggle(title: "SETTINGS_PAUSE_WHEN_SHOWING_CONTROLS",
                preferenceKey: kVLCSettingPauseWhenShowingControls)
    }

    static func section() -> SettingsSection? {
        .init(title: "SETTINGS_ACCESSIBILITY", items: [
            playerControlDuration,
            pauseWhenShowingControls
        ])
    }
}

// MARK: - Lab

enum Lab {
    static var debugLogging: SettingsItem {
        .toggle(title: "SETTINGS_DEBUG_LOG",
                preferenceKey: kVLCSaveDebugLogs)
    }

    static var exportLibrary: SettingsItem {
        .init(title: "SETTINGS_EXPORT_LIBRARY",
              subtitle: nil,
              action: .exportMediaLibrary)
    }

    static var exportSettings: SettingsItem {
        .init(title: "SETTINGS_EXPORT_LIST",
              subtitle: nil,
              action: .exportSettings)
    }

    static func section(isLabActivated: Bool) -> SettingsSection? {
        guard isLabActivated else { return nil }

        return .init(title: "SETTINGS_LAB", items: [
            debugLogging,
            exportLibrary,
            exportSettings
        ])
    }
}

// MARK: - watchOS

enum WatchOS {
    static var mediaLibrarySync: SettingsItem {
        let k = kVLCSettingSyncMediaLibrary
        return .init(title: "SETTINGS_SYNC_MEDIA_LIBRARY_TITLE",
                     subtitle: Localizer.getSubtitle(for: k),
                     action: .syncMediaLibraryAlert,
                     isTitleEmphasized: true
        )
    }

    static var mediaLibraryAutoSync: SettingsItem {
        let k = kVLCSettingAutomaticallySyncMediaLibrary
        return .init(title: "SETTINGS_AUTOMATICALLY_SYNC_MEDIA_LIBRARY_TITLE",
                     subtitle: Localizer.getSubtitle(for: k),
                     action: .showMenu(title: "SETTINGS_AUTOMATICALLY_SYNC_MEDIA_LIBRARY_TITLE", preferenceKey: k, hasInfo: true))
    }

    static var transfers: SettingsItem {
        .init(title: "SETTINGS_WATCHOS_TRANSFERS_TITLE",
              subtitle: "SETTINGS_WATCHOS_TRANSFERS_SUBTITLE",
              action: .transfers)
    }

    static func section() -> SettingsSection? {
        #if NO_WATCH
        return nil
        #else
        return .init(title: "SETTINGS_WATCHOS_TITLE", items: [
            mediaLibrarySync,
            mediaLibraryAutoSync,
            transfers
        ])
        #endif
    }
}

// MARK: - Reset

enum Reset {
    static var resetOptions: SettingsItem {
        .init(title: "SETTINGS_RESET",
              subtitle: nil,
              action: .displayResetAlert)
    }

    static func section() -> SettingsSection? {
        .init(title: "SETTINGS_RESET_TITLE",
              items: [resetOptions])
    }
}

// MARK: - Private

private enum Localizer {
    private static let localizer = NSObject()
    private static let settingsBundle = localizer.getSettingsBundle()!

    static func localizedTitle(key: String) -> String {
        settingsBundle.localizedString(forKey: key, value: key, table: "Root")
    }

    static func getSubtitle(for preferenceKey: String) -> String? {
        localizer.getSubtitle(for: preferenceKey)
    }
}
