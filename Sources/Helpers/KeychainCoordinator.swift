/*****************************************************************************
 * KeychainCoordinator.m
 * VLC for iOS
 *****************************************************************************
 * Copyright (c) 2017-2026 VideoLAN. All rights reserved.
 * $Id$
 *
 * Authors: Carola Nitz <caro # videolan.org>
 *          Swapnanil Dhol<swapnanildhol # gmail.com>
 *          İbrahim Çetin <mail # ibrahimcetin.dev>
 *          Diogo Simao Marques <dogo@videolabs.io>
 *
 * Refer to the COPYING file of the official project for license.
 *****************************************************************************/

import Foundation
import LocalAuthentication
import Security

@objc(VLCKeychainCoordinator)
class KeychainCoordinator: NSObject {
    // Shared instance of passcodeService
    @objc static let passcodeService = KeychainCoordinator(serviceIdentifier: "org.videolan.vlc-ios.passcode")

    let serviceIdentifier: String

    private weak var applicationLockController: PasscodeLockController?
    private var actionsAfterUnlock: [() -> Void] = []

    init(serviceIdentifier: String) {
        self.serviceIdentifier = serviceIdentifier
    }

    @objc var hasSecret: Bool {
        // If there is a passcode in keychain, passcode is enabled
        return secretFromKeychain != nil
    }

    @objc var isApplicationLocked: Bool {
        applicationLockController != nil
    }

    private var secretFromKeychain: String? {
        let item = try? XKKeychainGenericPasswordItem(forService: serviceIdentifier, account: serviceIdentifier)
        return item?.secret.stringValue
    }

    private func setSecret(_ secret: String) throws {
        let keychainItem = XKKeychainGenericPasswordItem()
        keychainItem.service = serviceIdentifier
        keychainItem.account = serviceIdentifier
        keychainItem.accessible = kSecAttrAccessibleAfterFirstUnlock
        keychainItem.secret.stringValue = secret

        try keychainItem.save()
    }

    @objc func updateSecretAccessibility() {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                    kSecAttrService as String: serviceIdentifier,
                                    kSecAttrAccount as String: serviceIdentifier]
        let attributes: [String: Any] = [kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock]
        SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
    }

    @objc func removeSecret() throws {
        try XKKeychainGenericPasswordItem.removeItems(forService: serviceIdentifier)
    }

    func isSecretValid(_ secret: String) -> Bool {
        secret == secretFromKeychain
    }

    @objc var secretLength: Int {
        secretFromKeychain?.count ?? 0
    }
}

// MARK: - Helper methods
extension KeychainCoordinator {
    func setSecret(isCancellable: Bool = true, completion: @escaping (Bool) -> Void) {
        showPasscodeController(action: .set, isCancellable: isCancellable) { [weak self] success, secret in
            guard let self else {
                return
            }

            do {
                if let secret {
                    try setSecret(secret)
                    completion(true)
                } else {
                    // if cancelled remove secret
                    try removeSecret()
                    completion(false)
                }
            } catch {
                completion(false)
            }
        }
    }

    /// If ``PasscodeLockController/cancellable`` is `false`, **completion** always takes `true` because it will be called only on success case.
    @objc func validateSecret(allowBiometricAuthentication: Bool = false, isCancellable: Bool = false, completion: @escaping (Bool) -> Void) {
        guard hasSecret else {
            return
        }

        showPasscodeController(action: .enter,
                               allowBiometricAuthentication: allowBiometricAuthentication,
                               isCancellable: isCancellable) { success, _ in
            completion(success)
        }
    }

    @objc func lockApplication(allowBiometricAuthentication: Bool, completion: @escaping () -> Void) {
        actionsAfterUnlock.append(completion)
        guard applicationLockController == nil,
              let presentingViewController = UIApplication.shared.dismissPresentedScreensAbovePlayer() else {
            return
        }

        let passcodeController = PasscodeLockController(action: .enter, keychainService: self) { [weak self] success, _ in
            guard success, let self else {
                return
            }

            applicationLockController = nil
            let actions = actionsAfterUnlock
            actionsAfterUnlock.removeAll()
            actions.forEach { $0() }
        }
        passcodeController.allowBiometricAuthentication = allowBiometricAuthentication
        applicationLockController = passcodeController

        present(passcodeController,
                from: presentingViewController,
                animated: UIApplication.shared.applicationState != .background)
    }

    /// The handler called on completion. On ``PasscodeAction/set`` action passcode provided. Otherwise nil.
    private func showPasscodeController(action: PasscodeAction, allowBiometricAuthentication: Bool = false, isCancellable: Bool = false, completion: @escaping (Bool, String?) -> Void) {
        // Check if a presentingViewController exists and passcode not already showing
        guard let presentingViewController, !isPasscodeControllerPresenting else {
            return
        }

        let passcodeController = PasscodeLockController(action: action, keychainService: self) { success, secret in
            completion(success, secret)
        }
        passcodeController.allowBiometricAuthentication = allowBiometricAuthentication
        passcodeController.isCancellable = isCancellable

        present(passcodeController, from: presentingViewController)
    }

    private func present(_ passcodeController: PasscodeLockController, from presentingViewController: UIViewController, animated: Bool = true) {
        let passcodeNavigationController = UINavigationController(rootViewController: passcodeController)
        passcodeNavigationController.modalPresentationStyle = .fullScreen
        passcodeNavigationController.modalTransitionStyle = .crossDissolve

        presentingViewController.present(passcodeNavigationController, animated: animated)
    }

    private var presentingViewController: UIViewController? {
        return UIApplication.shared.topViewController
    }

    private var isPasscodeControllerPresenting: Bool {
        guard let rootViewController = UIApplication.shared.activeKeyWindow?.rootViewController else {
            return false
        }

        let passcodeControllers = rootViewController.findViewControllers(ofType: PasscodeLockController.self)
        for controller in passcodeControllers where controller.keychainService === self {
            return true
        }

        return false
    }
}
