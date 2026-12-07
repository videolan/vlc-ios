/*****************************************************************************
 * EditToolbar.swift
 *
 * Copyright © 2018-2026 VLC authors and VideoLAN
 * Copyright © 2018-2026 Videolabs
 *
 * Authors: Soomin Lee <bubu@mikan.io>
 *          Diogo Simao Marques <dogo@videolabs.io>
 *          Felix Paul Kühne <fkuehne # videolan.org>
 *
 * Refer to the COPYING file of the official project for license.
 *****************************************************************************/

protocol EditToolbarDelegate: AnyObject {
    func editToolbarDidDelete(_ editToolbar: EditToolbar)
    func editToolbarDidAddToPlaylist(_ editToolbar: EditToolbar)
    func editToolbarDidAddToMediaGroup(_ editToolbar: EditToolbar)
    func editToolbarDidRemoveFromMediaGroup(_ editToolbar: EditToolbar)
    func editToolbarDidRename(_ editToolbar: EditToolbar)
    func editToolbarDidShare(_ editToolbar: EditToolbar)
    func editToolbarEmptySelection(_ editToolbar: EditToolbar) -> Bool
    func editToolbarCanRename(_ editToolbar: EditToolbar) -> Bool
}

class EditToolbar: NSObject {
    weak var delegate: EditToolbarDelegate?

    private(set) var items: [UIBarButtonItem] = []

    private lazy var addToPlaylistButton: UIBarButtonItem = {
        let addToPlaylistButton = UIBarButtonItem(title: NSLocalizedString("ADD_TO_PLAYLIST", comment: ""),
                                                  style: .plain,
                                                  target: self,
                                                  action: #selector(addToPlaylist))
        addToPlaylistButton.accessibilityLabel = NSLocalizedString("ADD_TO_PLAYLIST", comment: "")
        addToPlaylistButton.accessibilityHint = NSLocalizedString("ADD_TO_PLAYLIST_HINT", comment: "")
        return addToPlaylistButton
    }()

    private var addToMediaGroupButton: UIBarButtonItem!
    private var removeFromMediaGroupButton: UIBarButtonItem!
    private var renameButton: UIBarButtonItem!
    private var deleteButton: UIBarButtonItem!
    private(set) var shareButton: UIBarButtonItem!

    @objc func addToPlaylist() {
        delegate?.editToolbarDidAddToPlaylist(self)
    }

    @objc func addToMediaGroup() {
        delegate?.editToolbarDidAddToMediaGroup(self)
    }

    @objc func removeFromMediaGroup() {
        delegate?.editToolbarDidRemoveFromMediaGroup(self)
    }

    @objc func deleteSelection() {
        delegate?.editToolbarDidDelete(self)
    }

    @objc func renameSelection() {
        delegate?.editToolbarDidRename(self)
    }

    @objc func share() {
        delegate?.editToolbarDidShare(self)
    }

    func enableEditActions(_ enable: Bool) {
        addToPlaylistButton.isEnabled = enable
        addToMediaGroupButton.isEnabled = enable
        removeFromMediaGroupButton.isEnabled = enable
        renameButton.isEnabled = enable && delegate?.editToolbarCanRename(self) != false
        deleteButton.isEnabled = enable
        shareButton.isEnabled = enable
    }

    func enableEditActionsIfNeeded() {
        guard let delegate = delegate else {
            return
        }

        let isSelectionEmpty = delegate.editToolbarEmptySelection(self)
        enableEditActions(!isSelectionEmpty)
    }

    func updateEditToolbar(for model: MediaLibraryBaseModel) {
        var items: [UIBarButtonItem] = [addToPlaylistButton, .flexibleSpace()]

        for buttonType in EditButtonsFactory.buttonList(for: model) {
            switch buttonType {
            case .addToMediaGroup:
                items.append(addToMediaGroupButton)
            case .removeFromMediaGroup:
                items.append(removeFromMediaGroupButton)
            case .rename:
                items.append(renameButton)
            case .delete:
                items.append(deleteButton)
            case .share:
                items.append(shareButton)
            //Not supported in edit mode
            case .addToPlaylist,
                 .play,
                 .playNextInQueue,
                 .appendToQueue,
                 .playAsAudio,
                 .markAsSeen,
                 .markAsUnseen:
                break
            case .updateAppContext, .sendMessage, .sendMessageData, .transferFile, .transferUserInfo, .transferComplicationUserInfo, .transferMetadata:
                break
            }
        }

        self.items = items
        enableEditActions(false)
    }

    private func setupButtons() {
        let buttons = EditButtonsFactory.generate(buttons: [.addToMediaGroup, .removeFromMediaGroup,
                                                            .rename, .delete, .share])
        for button in buttons {
            switch button.identifier {
            case .addToMediaGroup:
                addToMediaGroupButton = button.barButtonItem(self, #selector(addToMediaGroup))
            case .removeFromMediaGroup:
                removeFromMediaGroupButton = button.barButtonItem(self, #selector(removeFromMediaGroup))
            case .rename:
                renameButton = button.barButtonItem(self, #selector(renameSelection))
            case .delete:
                deleteButton = button.barButtonItem(self, #selector(deleteSelection))
            case .share:
                shareButton = button.barButtonItem(self, #selector(share))
            //Not supported in edit mode
            case .addToPlaylist,
                 .play,
                 .playNextInQueue,
                 .appendToQueue,
                 .playAsAudio,
                 .markAsSeen,
                 .markAsUnseen:
                break
            case .updateAppContext, .sendMessage, .sendMessageData, .transferFile, .transferUserInfo, .transferComplicationUserInfo, .transferMetadata:
                break
            }
        }
    }

    override init() {
        super.init()
        setupButtons()
    }
}
