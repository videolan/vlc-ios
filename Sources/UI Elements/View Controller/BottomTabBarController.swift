/*****************************************************************************
 * BottomTabBarController.swift
 * VLC for iOS
 *****************************************************************************
 * Copyright (c) 2025-2026 VideoLAN. All rights reserved.
 * $Id$
 *
 * Authors: Diogo Simao Marques <dogo@videolabs.io>
 *          Neo Salmon <neos_dev@outlook.com>
 *
 * Refer to the COPYING file of the official project for license.
 *****************************************************************************/

import SwiftUI

extension Notification.Name {
    static let VLCMiniPlayerDisplayedNotification = Notification.Name(kVLCMiniPlayerDisplayedNotification)
    static let VLCMiniPlayerHiddenNotification = Notification.Name(kVLCMiniPlayerHiddenNotification)
}

@objc(VLCBottomTabBarController)
class BottomTabBarController: UITabBarController {
    // MARK: - Properties

    open override var preferredStatusBarStyle: UIStatusBarStyle {
        return PresentationTheme.current.colors.statusBarStyle
    }

    private lazy var audioMiniPlayer: AudioMiniPlayer = {
        let miniPlayer = AudioMiniPlayer()
        if #unavailable(iOS 26) {
            miniPlayer.translatesAutoresizingMaskIntoConstraints = false
        }

        return miniPlayer
    }()

    private static let legacyContentInsetConstant: CGFloat = 8
    private var legacyMiniPlayerNeedsUpdatedConstraints: Bool = false
    private var legacyMiniPlayerConstraints: [NSLayoutConstraint] = []
    private var legacyMiniPlayerBottomConstraint: NSLayoutConstraint?

    @objc
    public private(set) var isMiniPlayerVisible: Bool = false

    @objc
    public var miniPlayerZoomEndpoint: ZoomTransitionEndpoint? {
        audioMiniPlayer
    }

    private var transferStatusBottomAnchorNeedsRefresh: Bool = false
    private var transferStatusBannerController: VLCTransferStatusBannerController!

    private(set) var floatingActionButtonController: FloatingActionButtonController!

    #if os(iOS)
    override var viewControllers: [UIViewController]? {
        didSet {
            updateLegacyMiniPlayerSafeAreaInsets()
        }
    }
    #endif

    // MARK: - Init

    override func viewDidLoad() {
        super.viewDidLoad()

        transferStatusBannerController = VLCTransferStatusBannerController(containerView: view, delegate: self)
        floatingActionButtonController = FloatingActionButtonController(containerView: view,
                                                                        transferStatusLayoutGuide: transferStatusBannerController.bannerLayoutGuide)

        #if os(iOS)
        if #available(iOS 26.0, *) {
            NotificationCenter.default.addObserver(self, selector: #selector(handleUserDefaultsDidChange),
                                                   name: UserDefaults.didChangeNotification, object: nil)
            
            handleUserDefaultsDidChange()
        }
        #endif
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()

        if #unavailable(iOS 26.0) {
            tabBar.layer.shadowPath = UIBezierPath(rect: tabBar.bounds).cgPath
            if legacyMiniPlayerNeedsUpdatedConstraints {
                setupMiniPlayerLayout()
            }
            if transferStatusBottomAnchorNeedsRefresh {
                refreshTransferStatusBottomAnchor()
            }
        }
    }

    #if os(iOS)
    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        PresentationTheme.traitCollectionDidChange(from: previousTraitCollection, to: traitCollection)

        guard #unavailable(iOS 26) else { return }

        if traitCollection.horizontalSizeClass != previousTraitCollection?.horizontalSizeClass {
            transferStatusBottomAnchorNeedsRefresh = true
            legacyMiniPlayerNeedsUpdatedConstraints = isMiniPlayerVisible
        }
    }
    #endif

    // MARK: - Mini-player display

    @objc
    func displayMiniPlayer(_ display: Bool, animated: Bool) {
        #if os(iOS)
        if #available(iOS 26, *) {
            setBottomAccessory(display ? UITabAccessory(contentView: audioMiniPlayer) : nil, animated: animated)
            isMiniPlayerVisible = display
            if display {
                audioMiniPlayer.prepare(forMediaPlayback: PlaybackService.sharedInstance())
            }
        } else if display {
            view.addSubview(audioMiniPlayer)
            isMiniPlayerVisible = true
            setupMiniPlayerLayout()
            audioMiniPlayer.prepare(forMediaPlayback: PlaybackService.sharedInstance())
            guard let legacyMiniPlayerBottomConstraint else { return }
            legacyMiniPlayerBottomConstraint.constant = legacyMiniPlayerOffscreenConstant
            view.layoutIfNeeded()
            UIView.animate(withDuration: animated ? 0.2 : 0) {
                self.animateLegacyMiniPlayerShow()
            }
        } else {
            isMiniPlayerVisible = false
            view.layoutIfNeeded()
            UIView.animate(withDuration: animated ? 0.2 : 0, animations: {
                self.animateLegacyMiniPlayerHide()
            }, completion: { _ in
                if !self.isMiniPlayerVisible {
                    self.audioMiniPlayer.removeFromSuperview()
                }
            })
        }
        #else
        if display {
            self.ornaments = [UIHostingOrnament(sceneAnchor: .bottom, content: {
                AudioMiniPlayerOrnamentView()
                    .glassBackgroundEffect()
                    .scenePadding()
            })]
        } else {
            self.ornaments = []
        }
        isMiniPlayerVisible = display
        #endif

        NotificationCenter.default.post(name: display ? .VLCMiniPlayerDisplayedNotification : .VLCMiniPlayerHiddenNotification, object: self)
    }

    private var legacyMiniPlayerPinsToSafeArea: Bool {
        guard #available(iOS 18, *) else { return false }
        return traitCollection.horizontalSizeClass == .regular && UIDevice.current.userInterfaceIdiom == .pad
    }

    private var legacyMiniPlayerOffscreenConstant: CGFloat {
        let height = CGFloat(audioMiniPlayer.contentHeight)
        return legacyMiniPlayerPinsToSafeArea ? view.safeAreaInsets.bottom + height : tabBar.bounds.height + height
    }

    private func updateLegacyMiniPlayerSafeAreaInsets() {
        guard #unavailable(iOS 26) else { return }
        let bottomInset = isMiniPlayerVisible ? CGFloat(audioMiniPlayer.contentHeight) + Self.legacyContentInsetConstant * 2 : 0
        viewControllers?.forEach {
            $0.additionalSafeAreaInsets.bottom = bottomInset
        }
    }

    private func animateLegacyMiniPlayerShow() {
        guard let legacyMiniPlayerBottomConstraint else { return }
        legacyMiniPlayerBottomConstraint.constant = -Self.legacyContentInsetConstant
        updateLegacyMiniPlayerSafeAreaInsets()
        refreshTransferStatusBottomAnchor()
        view.layoutIfNeeded()
    }

    private func animateLegacyMiniPlayerHide() {
        guard let legacyMiniPlayerBottomConstraint else { return }
        legacyMiniPlayerBottomConstraint.constant = legacyMiniPlayerOffscreenConstant
        updateLegacyMiniPlayerSafeAreaInsets()
        refreshTransferStatusBottomAnchor()
        view.layoutIfNeeded()
    }

    private func setupMiniPlayerLayout() {
        guard isMiniPlayerVisible else { return }

        NSLayoutConstraint.deactivate(legacyMiniPlayerConstraints)

        legacyMiniPlayerConstraints = [
            audioMiniPlayer.heightAnchor.constraint(equalToConstant: CGFloat(audioMiniPlayer.contentHeight))
        ]

        if traitCollection.horizontalSizeClass == .regular {
            if legacyMiniPlayerPinsToSafeArea {
                legacyMiniPlayerBottomConstraint = audioMiniPlayer.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -Self.legacyContentInsetConstant)
            } else {
                legacyMiniPlayerBottomConstraint = audioMiniPlayer.bottomAnchor.constraint(equalTo: tabBar.topAnchor, constant: -Self.legacyContentInsetConstant)
            }

            legacyMiniPlayerConstraints.append(contentsOf: [
                audioMiniPlayer.centerXAnchor.constraint(equalTo: view.safeAreaLayoutGuide.centerXAnchor),
                audioMiniPlayer.widthAnchor.constraint(equalTo: view.safeAreaLayoutGuide.widthAnchor, multiplier: AudioMiniPlayer.largeScreenWidthFactor),
                legacyMiniPlayerBottomConstraint!
            ])
        } else {
            legacyMiniPlayerBottomConstraint = audioMiniPlayer.bottomAnchor.constraint(equalTo: tabBar.topAnchor, constant: -Self.legacyContentInsetConstant)
            legacyMiniPlayerConstraints.append(contentsOf: [
                audioMiniPlayer.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor, constant: Self.legacyContentInsetConstant),
                audioMiniPlayer.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor, constant: -Self.legacyContentInsetConstant),
                legacyMiniPlayerBottomConstraint!
            ])
        }

        NSLayoutConstraint.activate(legacyMiniPlayerConstraints)
        legacyMiniPlayerNeedsUpdatedConstraints = false
    }

    // MARK: - Helpers

    #if os(iOS)
    @objc
    @available(iOS 26.0, *)
    private func handleUserDefaultsDidChange() {
        DispatchQueue.main.async {
            self.tabBarMinimizeBehavior = UserDefaults.standard.bool(forKey: kVLCSettingMinimizeTabBar) ? .onScrollDown : .never
        }
    }
    #endif
}

#if os(iOS)
// MARK: - Sidebar availability

extension UITabBarController {
    var isSidebarAvailable: Bool {
        if #available(iOS 27.0, *),
           sidebar.responds(to: NSSelectorFromString("isAvailable")) {
            return sidebar.value(forKey: "isAvailable") as? Bool ?? false
        }

        if #available(iOS 18.0, *) {
            return UIDevice.current.userInterfaceIdiom == .pad
        }

        return false
    }

    var isSidebarShown: Bool {
        guard #available(iOS 18.0, *) else {
            return false
        }

        return isSidebarAvailable && !sidebar.isHidden
    }
}
#endif

// MARK: Transfer status

extension BottomTabBarController: VLCTransferStatusBannerControllerDelegate {
    func refreshTransferStatusBottomAnchor() {
        transferStatusBannerController.refreshBottomAnchor()
        transferStatusBottomAnchorNeedsRefresh = false
    }

    func bottomAnchor(forTransferStatusBanner controller: VLCTransferStatusBannerController!) -> NSLayoutYAxisAnchor! {
        #if os(visionOS)
        if #available(visionOS 26, *) {
            return contentLayoutGuide.bottomAnchor
        } else {
            return view.safeAreaLayoutGuide.bottomAnchor
        }
        #else
        if #available(iOS 26, *) {
            return contentLayoutGuide.bottomAnchor
        } else if isMiniPlayerVisible {
            return audioMiniPlayer.topAnchor
        } else if #available(iOS 18, *) {
            return traitCollection.horizontalSizeClass == .regular && UIDevice.current.userInterfaceIdiom == .pad
            ? view.safeAreaLayoutGuide.bottomAnchor : tabBar.topAnchor
        } else {
            return tabBar.topAnchor
        }
        #endif
    }

    func safeAreaLayoutGuide(forTransferStatusBanner controller: VLCTransferStatusBannerController!) -> UILayoutGuide! {
        if #available(iOS 26, visionOS 26, *) {
            return contentLayoutGuide
        } else {
            return view.safeAreaLayoutGuide
        }
    }

    func transferStatusBannerWasTapped(_ controller: VLCTransferStatusBannerController!) {
        let transferVC = VLCTransferViewController()
        transferVC.navigationItem.leftBarButtonItem = UIBarButtonItem(barButtonSystemItem: .close, target: self, action: #selector(dismissTransfersViewController))
        present(UINavigationController(rootViewController: transferVC), animated: true)
    }

    @objc
    private func dismissTransfersViewController(_ sender: Any) {
        dismiss(animated: true)
    }
}
