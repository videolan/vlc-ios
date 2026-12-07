/*****************************************************************************
 * AddToCollectionViewController.swift
 *
 * Copyright © 2020-2026 VLC authors and VideoLAN
 *
 * Authors: Soomin Lee <bubu@mikan.io>
 *          Andrew Breckenridge <asbreckenridge # me.com>
 *          Diogo Simao Marques <dogo@videolabs.io>
 *          Felix Paul Kühne <fkuehne # videolan.org>
 *
 * Refer to the COPYING file of the official project for license.
 *****************************************************************************/

import Foundation
import UIKit

protocol AddToCollectionViewControllerDelegate: AnyObject {
    func addToCollectionViewController(_ addToCollectionViewController: AddToCollectionViewController,
                                       didSelectCollection collection: MediaCollectionModel)
    func addToCollectionViewController(_ addToPlaylistViewController: AddToCollectionViewController,
                                       newCollectionName name: String,
                                       from mlType: MediaCollectionModel.Type)
    func addToCollectionViewControllerMoveCollections(_
                                                      addToCollectionViewController: AddToCollectionViewController)
}

class AddToCollectionViewController: UIViewController {
    fileprivate enum Action {
        case create
        case moveToRoot
    }

    @IBOutlet private weak var collectionView: UICollectionView!

    private let actionsSection = 0
    private let actionCellIdentifier = "AddToCollectionActionCell"
    private let collectionCellIdentifier = "AddToCollectionCell"
    private let artworkSize = CGSize(width: 48, height: 48)
    private let artworkCornerRadius: CGFloat = 5
    private var collectionModelType: MediaCollectionModel.Type?
    private var actions = [Action]()

    var mlCollection = [MediaCollectionModel]()

    weak var delegate: AddToCollectionViewControllerDelegate?

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.navigationBar.prefersLargeTitles = false
        collectionView.reloadData()
    }

    override init(nibName nibNameOrNil: String?, bundle nibBundleOrNil: Bundle?) {
        super.init(nibName: nibNameOrNil, bundle: nibBundleOrNil)
        initViews()
        NotificationCenter.default.addObserver(self,
                                               selector: #selector(themeDidChange),
                                               name: .VLCThemeDidChangeNotification,
                                               object: nil)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override var preferredStatusBarStyle: UIStatusBarStyle {
        return PresentationTheme.current.colors.statusBarStyle
    }

    @objc private func themeDidChange() {
        view.backgroundColor = PresentationTheme.current.colors.background
        collectionView.backgroundColor = PresentationTheme.current.colors.background
        collectionView.reloadData()
#if os(iOS)
        setNeedsStatusBarAppearanceUpdate()
#endif
    }

    @objc private func dismissView() {
        dismiss(animated: true, completion: nil)
    }

    func updateInterface(for collectionModelType: MediaCollectionModel.Type) {
        if collectionModelType is VLCMLPlaylist.Type {
            title = NSLocalizedString("ADD_TO_PLAYLIST", comment: "")
            actions = [.create]
        } else {
            title = NSLocalizedString("ADD_TO_MEDIA_GROUP", comment: "")
            actions = [.create, .moveToRoot]
        }
        self.collectionModelType = collectionModelType
    }

    // MARK: - Create new Actions

    private func handleMoveCollection() {
        delegate?.addToCollectionViewControllerMoveCollections(self)
    }

    private func handleNewCollection() {
        guard let collectionModelType = collectionModelType else {
            assertionFailure("AddToCollectionViewController: handleNewCollection: Failed to retrieve type")
            return
        }

        var title: String
        var description: String
        var placeholder: String

        if collectionModelType is VLCMLPlaylist.Type {
            title = NSLocalizedString("PLAYLISTS", comment: "")
            description = NSLocalizedString("PLAYLIST_DESCRIPTION", comment: "")
            placeholder = NSLocalizedString("PLAYLIST_PLACEHOLDER", comment: "")
        } else {
            title = NSLocalizedString("MEDIA_GROUPS", comment: "")
            description = NSLocalizedString("MEDIA_GROUPS_DESCRIPTION", comment: "")
            placeholder = NSLocalizedString("MEDIA_GROUPS_PLACEHOLDER", comment: "")
        }

        let alertController = UIAlertController(title: title,
                                                message: description,
                                                preferredStyle: .alert)

        alertController.addTextField(configurationHandler: {
            textField in
            textField.placeholder = placeholder
        })

        let cancelButton = UIAlertAction(title: NSLocalizedString("BUTTON_CANCEL", comment: ""),
                                         style: .default)

        let confirmAction = UIAlertAction(title: NSLocalizedString("BUTTON_DONE", comment: ""),
                                          style: .default) {
            [weak alertController] _ in
            guard let alertController = alertController,
                  let textField = alertController.textFields?.first else { return }

            guard let text = textField.text, text != "" else {
                DispatchQueue.main.async {
                    VLCAlertViewController.alertViewManager(title: NSLocalizedString("ERROR_EMPTY_NAME",
                                                                                     comment: ""),
                                                            viewController: self)
                }
                return
            }
            self.delegate?.addToCollectionViewController(self,
                                                         newCollectionName: text,
                                                         from: collectionModelType)
        }
        alertController.addAction(cancelButton)
        alertController.addAction(confirmAction)
        present(alertController, animated: true, completion: nil)
    }
}

// MARK: - Private initializers

private extension AddToCollectionViewController {
    private func initViews() {
        Bundle.main.loadNibNamed("AddToCollectionView", owner: self, options: nil)
        view.backgroundColor = PresentationTheme.current.colors.background
        setupNavigationBar()
        setupCollectionView()
    }

    private func setupNavigationBar() {
        let closeButton = UIBarButtonItem(barButtonSystemItem: .close,
                                          target: self,
                                          action: #selector(dismissView))
        closeButton.tintColor = PresentationTheme.current.colors.orangeUI
        navigationItem.leftBarButtonItem = closeButton
    }

    private func setupCollectionView() {
        var listConfiguration = UICollectionLayoutListConfiguration(appearance: .insetGrouped)
        listConfiguration.backgroundColor = .clear
        collectionView.register(UICollectionViewListCell.self, forCellWithReuseIdentifier: actionCellIdentifier)
        collectionView.register(UICollectionViewListCell.self, forCellWithReuseIdentifier: collectionCellIdentifier)
        collectionView.delegate = self
        collectionView.dataSource = self
        collectionView.collectionViewLayout = UICollectionViewCompositionalLayout.list(using: listConfiguration)
        collectionView.backgroundColor = PresentationTheme.current.colors.background
    }
}

// MARK: - Cell configuration

private extension AddToCollectionViewController {
    private func configure(_ cell: UICollectionViewListCell, for action: Action) {
        let colors = PresentationTheme.current.colors
        var content = cell.defaultContentConfiguration()

        switch action {
        case .create:
            content.image = UIImage(systemName: "plus")
            if collectionModelType is VLCMLPlaylist.Type {
                content.text = NSLocalizedString("PLAYLIST_CREATION", comment: "")
                cell.accessibilityHint = NSLocalizedString("PLAYLIST_CREATION_HINT", comment: "")
            } else {
                content.text = NSLocalizedString("MEDIA_GROUP_CREATION", comment: "")
                cell.accessibilityHint = NSLocalizedString("MEDIA_GROUP_CREATION_HINT", comment: "")
            }
        case .moveToRoot:
            content.image = UIImage(systemName: "rectangle.stack.badge.minus")
            content.text = NSLocalizedString("MEDIA_GROUP_MOVE_TO_ROOT", comment: "")
            cell.accessibilityHint = NSLocalizedString("MEDIA_GROUP_MOVE_TO_ROOT_HINT", comment: "")
        }

        content.imageProperties.tintColor = colors.orangeUI
        content.imageProperties.reservedLayoutSize = artworkSize
        content.textProperties.color = colors.cellTextColor
        cell.contentConfiguration = content
        cell.accessibilityTraits = .button
        applyBackground(to: cell)
    }

    private func configure(_ cell: UICollectionViewListCell, for collection: MediaCollectionModel) {
        let colors = PresentationTheme.current.colors
        var content = UIListContentConfiguration.subtitleCell()

        content.text = collection.title()
        if let playlist = collection as? VLCMLPlaylist {
            content.secondaryText = playlist.numberOfTracksString() + " · " + playlist.durationString()
            cell.accessibilityLabel = playlist.accessibilityText()
        } else if let mediaGroup = collection as? VLCMLMediaGroup {
            content.secondaryText = String(format: "%@ · %@", mediaGroup.numberOfTracksString(), mediaGroup.mediaDuration())
            cell.accessibilityLabel = mediaGroup.accessibilityText()
        }

        content.image = artwork(for: collection)
        content.imageProperties.maximumSize = artworkSize
        content.imageProperties.reservedLayoutSize = artworkSize
        content.imageProperties.cornerRadius = artworkCornerRadius
        content.textProperties.color = colors.cellTextColor
        content.secondaryTextProperties.color = colors.cellDetailTextColor
        cell.contentConfiguration = content
        cell.accessibilityTraits = .button
        applyBackground(to: cell)
    }

    private func applyBackground(to cell: UICollectionViewListCell) {
        cell.configurationUpdateHandler = { cell, state in
            var background = UIBackgroundConfiguration.listGroupedCell().updated(for: state)
            if !state.isHighlighted && !state.isSelected {
                background.backgroundColor = PresentationTheme.current.colors.cardBackground
            }
            cell.backgroundConfiguration = background
        }
    }

    private func artwork(for collection: MediaCollectionModel) -> UIImage {
        let side = artworkSize.width
        guard let thumbnail = collection.thumbnail() else {
            return VLCPlaceholderArtwork.placeholderImage(forName: collection.placeholderName(),
                                                          pixelSize: side * traitCollection.displayScale)
        }

        let scale = max(side / thumbnail.size.width, side / thumbnail.size.height)
        let drawSize = CGSize(width: thumbnail.size.width * scale, height: thumbnail.size.height * scale)
        let renderer = UIGraphicsImageRenderer(size: artworkSize, format: UIGraphicsImageRendererFormat(for: traitCollection))
        return renderer.image { _ in
            thumbnail.draw(in: CGRect(x: (side - drawSize.width) / 2, y: (side - drawSize.height) / 2,
                                      width: drawSize.width, height: drawSize.height))
        }
    }
}

// MARK: - UICollectionViewDelegate

extension AddToCollectionViewController: UICollectionViewDelegate {
    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        collectionView.deselectItem(at: indexPath, animated: true)

        if indexPath.section == actionsSection {
            switch actions[indexPath.item] {
            case .create:
                handleNewCollection()
            case .moveToRoot:
                handleMoveCollection()
            }
            return
        }

        guard indexPath.row <= mlCollection.count else {
            assertionFailure("AddToPlaylistViewController: didSelectItemAt: IndexPath out of range.")
            return
        }

        delegate?.addToCollectionViewController(self, didSelectCollection: mlCollection[indexPath.row])
    }
}

// MARK: - UICollectionViewDataSource

extension AddToCollectionViewController: UICollectionViewDataSource {

    func reloadData() {
        self.collectionView.reloadData()
    }

    func numberOfSections(in collectionView: UICollectionView) -> Int {
        return 2
    }

    func collectionView(_ collectionView: UICollectionView,
                        numberOfItemsInSection section: Int) -> Int {
        return section == actionsSection ? actions.count : mlCollection.count
    }

    func collectionView(_ collectionView: UICollectionView,
                        cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let identifier = indexPath.section == actionsSection ? actionCellIdentifier : collectionCellIdentifier
        guard let cell = collectionView.dequeueReusableCell(withReuseIdentifier: identifier,
                                                            for: indexPath) as? UICollectionViewListCell else {
            return UICollectionViewCell()
        }

        if indexPath.section == actionsSection {
            configure(cell, for: actions[indexPath.item])
        } else {
            configure(cell, for: mlCollection[indexPath.item])
        }
        return cell
    }
}
