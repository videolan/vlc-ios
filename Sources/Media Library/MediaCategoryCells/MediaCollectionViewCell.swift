/*****************************************************************************
 * MediaCollectionViewCell.swift
 * VLC for iOS
 *****************************************************************************
 * Copyright (c) 2018-2026 VideoLAN. All rights reserved.
 * $Id$
 *
 * Authors: Carola Nitz <nitz.carola # googlemail.com>
 *          Diogo Simao Marques <dogo@videolabs.io>
 *          Pratik Ray <raypratik365@gmail.com>
 *          Felix Paul Kühne <fkuehne # videolan.org>
 *
 * Refer to the COPYING file of the official project for license.
 *****************************************************************************/

import Foundation
import UIKit

// MARK: - Delegate
protocol MediaCollectionViewCellDelegate: AnyObject {
    func mediaCollectionViewCellHandleDelete(of cell: MediaCollectionViewCell)
    func mediaCollectionViewCellMediaTapped(in cell: MediaCollectionViewCell)
    func mediaCollectionViewCellSetScrolledCellIndex(of cell: MediaCollectionViewCell?)
    func mediaCollectionViewCellGetScrolledCell() -> MediaCollectionViewCell?
    func mediaCollectionViewCellGetModel() -> MediaLibraryBaseModel?
}

protocol MediaCollectionViewCellEnqueueDelegate: MediaCollectionViewCellDelegate {
    func mediaCollectionViewCellHandleEnqueue(of cell: MediaCollectionViewCell)
}

// MARK: -
class MediaCollectionViewCell: BaseCollectionViewCell, UIScrollViewDelegate {

    // MARK: MediaGroupIndicator

    private struct MediaGroupIndicator {
        let description: String
        let mediaGroupName: String
    }

    // MARK: - Properties

    @IBOutlet weak var thumbnailView: VLCArtworkImageView!
    @IBOutlet weak var animationImageView: UIImageView!
    @IBOutlet private(set) weak var titleLabel: VLCMarqueeLabel!
    @IBOutlet private(set) weak var sizeDescriptionLabel: VLCMarqueeLabel!
    @IBOutlet private(set) weak var lastPlayedLabel: UILabel!
    @IBOutlet private weak var newIndicator: UIImageView!
    @IBOutlet private weak var titleNewIndicator: UIImageView!
    @IBOutlet weak var deleteButton: UIButton!
    @IBOutlet private(set) weak var deleteButtonHeight: NSLayoutConstraint!
    @IBOutlet weak var enqueueButton: UIButton!
    @IBOutlet private(set) weak var enqueueButtonWidth: NSLayoutConstraint!
    @IBOutlet private(set) weak var thumbnailWidth: NSLayoutConstraint!

    @IBOutlet weak var scrollView: UIScrollView!
    @IBOutlet weak var scrollContentView: UIView!
    @IBOutlet weak var checkboxImageView: UIImageView!
    @IBOutlet weak var selectionOverlay: UIView!
    @IBOutlet weak var dragIndicatorImageView: UIImageView!

    @IBOutlet weak var labelsViewTrailingConstraint: NSLayoutConstraint!
    @IBOutlet weak var sizeDescriptionLabelTrailingConstraint: NSLayoutConstraint!
    @IBOutlet private weak var titleLabelTrailingConstraint: NSLayoutConstraint!
    @IBOutlet weak var scrollViewLeadingConstraint: NSLayoutConstraint!
    private var defaultTrailingConstant: CGFloat = -4.0

    private var maxXOffset: CGFloat = 0.0
    private var vibrationTriggered: Bool = false
    private var isDeleteDisplayed: Bool = false
    private var hasXGoneNegative: Bool = false
    private var mediaGroupIndicator: MediaGroupIndicator?

    private let playbackService: PlaybackService = PlaybackService.sharedInstance()
    private static let enqueueButtonDefaultWidth: CGFloat = 80.0
    private static let thumbnailCornerRadius: CGFloat = 5.0
    static let isIpad = UIDevice.current.userInterfaceIdiom == UIUserInterfaceIdiom.pad

    private var swipeActionsWidth: CGFloat {
        return deleteButton.frame.width + enqueueButtonWidth.constant
    }

    private var enqueueDelegate: MediaCollectionViewCellEnqueueDelegate? {
        return delegate as? MediaCollectionViewCellEnqueueDelegate
    }

    private var isEmptyCollection: Bool {
        if let playlist = media as? VLCMLPlaylist {
            return playlist.nbMedia() == 0
        }

        return false
    }

    var ignoreThemeDidChange: Bool = false
    var isEditing: Bool = false
    var isMediaBeingPlayed: Bool = false
    var lastPlayed: Bool = false
    weak var delegate: MediaCollectionViewCellDelegate?

    var showsNewIndicator: Bool = false {
        didSet {
            newIndicator.isHidden = !showsNewIndicator
            updateSizeDescriptionLabelConstraint()
        }
    }

    private var showsTitleNewIndicator: Bool = false {
        didSet {
            titleNewIndicator.isHidden = !showsTitleNewIndicator
            titleLabelTrailingConstraint.constant = showsTitleNewIndicator
                ? titleNewIndicator.intrinsicContentSize.width + BaseCollectionViewCell.newIndicatorSpacing
                : 0
        }
    }

    override var media: VLCMLObject? {
        didSet {
            showsNewIndicator = false
            showsTitleNewIndicator = false
            if let media = media as? VLCMLMedia {
                if media.subtype() == .albumTrack {
                    update(audiotrack: media)
                } else {
                    update(media: media)
                }
            } else if let album = media as? VLCMLAlbum {
                update(album:album)
            } else if let artist = media as? VLCMLArtist {
                update(artist:artist)
            } else if let playlist = media as? VLCMLPlaylist {
                update(playlist: playlist)
            } else if let genre = media as? VLCMLGenre {
                update(genre: genre)
            } else if let mediaGroup = media as? VLCMLMediaGroup {
                update(mediaGroup: mediaGroup)
            } else if let folder = media as? VLCMLFolder {
                update(folder: folder)
            } else {
                assertionFailure("MovieCollectionViewCell: media: Needs to be of a supported Type.")
            }

            updateSwipeActions()
        }
    }

    override var checkImageView: UIImageView? {
        return checkboxImageView
    }

    override var selectionViewOverlay: UIView? {
        return selectionOverlay
    }

    override var secondDescriptionLabelView: UILabel? {
        return sizeDescriptionLabel
    }

    override var isSelected: Bool {
        didSet {
            checkboxImageView.image = isSelected ? UIImage(named: "checkboxSelected")
            : UIImage(named: "checkboxEmpty")
        }
    }

    private var enableMarquee: Bool {
        return !UserDefaults.standard.bool(forKey: kVLCSettingEnableMediaCellTextScrolling)
    }

    // MARK: - Init

    override func awakeFromNib() {
        super.awakeFromNib()
        thumbnailView.accessibilityIgnoresInvertColors = true

        lastPlayedLabel.text = NSLocalizedString("LAST_PLAYED_PLAYLIST_LABEL_TITLE", comment: "")
        lastPlayedLabel.textColor = PresentationTheme.current.colors.orangeUI
        NSLayoutConstraint.activate([
            lastPlayedLabel.widthAnchor.constraint(greaterThanOrEqualToConstant: lastPlayedLabel.intrinsicContentSize.width)
        ])
        newIndicator.image = BaseCollectionViewCell.newIndicatorImage
        titleNewIndicator.image = BaseCollectionViewCell.newIndicatorImage

        titleLabel.labelize = enableMarquee
        sizeDescriptionLabel.labelize = enableMarquee
        sizeDescriptionLabel.font = UIFont.preferredFont(forTextStyle: .subheadline)

        let defaultConstant: CGFloat = MediaCollectionViewCell.getDefaultConstant()
        thumbnailWidth.constant = defaultConstant
        thumbnailView.contentMode = .scaleAspectFill
        deleteButtonHeight.constant = defaultConstant

        setupScrollView()
        setupGestureRecognizer()
        showCheckmark(false)
        deleteButton.setTitle(nil, for: .normal)
        let deleteImage = UIImage(named: "delete")?.withRenderingMode(.alwaysTemplate)
        deleteButton.setImage(deleteImage, for: .normal)
        deleteButton.tintColor = .white
        deleteButton.accessibilityLabel = NSLocalizedString("BUTTON_DELETE", comment: "")
        deleteButton.accessibilityHint = NSLocalizedString("DELETE_HINT", comment: "")
        deleteButton.layer.cornerRadius = 5.0
        deleteButton.backgroundColor = .systemRed
        enqueueButton.setTitle(nil, for: .normal)
        let enqueueImage = UIImage(named: "playNextInQueue")?.withRenderingMode(.alwaysTemplate)
        enqueueButton.setImage(enqueueImage, for: .normal)
        enqueueButton.tintColor = .white
        enqueueButton.accessibilityLabel = NSLocalizedString("ENQUEUE_LABEL", comment: "")
        enqueueButton.accessibilityHint = NSLocalizedString("APPEND_TO_QUEUE_HINT", comment: "")
        enqueueButton.layer.cornerRadius = 5.0
        enqueueButton.backgroundColor = PresentationTheme.current.colors.orangeUI
        hideEnqueueButton()

        let notificationCenter = NotificationCenter.default
        notificationCenter.addObserver(self, selector: #selector(themeDidChange),
                                       name: .VLCThemeDidChangeNotification,
                                       object: nil)
        notificationCenter.addObserver(self, selector: #selector(dynamicFontSizeChange),
                                       name: UIContentSizeCategory.didChangeNotification,
                                       object: nil)

        themeDidChange()
        dynamicFontSizeChange()
    }

    // MARK: - Public methods

    func resetScrollView(_ completion: ((Bool) -> Void)? = nil) {
        let offset: CGPoint = CGPoint(x: 0, y: scrollView.contentOffset.y)
        UIView.animate(withDuration: 0.3, animations: {
            self.scrollView.setContentOffset(offset, animated: false)
        }, completion: completion)
        isDeleteDisplayed = false
    }

    func disableScrollView() {
        if isDeleteDisplayed {
            resetScrollView()
        }
        scrollView.isScrollEnabled = false
        scrollView.isUserInteractionEnabled = false
    }

    func enableScrollView() {
        scrollView.isScrollEnabled = true
        scrollView.isUserInteractionEnabled = true
    }

    func applyScrolling(x: CGFloat, y: CGFloat) {
        let offset = CGPoint(x: x, y: y)
        scrollView.setContentOffset(offset, animated: true)
    }

    func scrollViewWillBeginDecelerating(_ scrollView: UIScrollView) {
        var x: CGFloat = 0

        if hasXGoneNegative {
            // Disable the scroll view from bouncing to the right
            hasXGoneNegative = false
        } else if isDeleteDisplayed &&
                    (scrollView.contentOffset.x < maxXOffset || maxXOffset == 0) {
            // The user wants to hide the delet button or the delete button
            // is displayed and the user tapped outside of the button
            isDeleteDisplayed = false
        } else if !vibrationTriggered {
            // The user wants to display the delete button
            x = swipeActionsWidth
            isDeleteDisplayed = true
            delegate?.mediaCollectionViewCellSetScrolledCellIndex(of: self)
        } else {
            // The user scrolled until the vibration
            vibrationTriggered = false
            scrollContentView.isHidden = false
            isDeleteDisplayed = false
            delegate?.mediaCollectionViewCellHandleDelete(of: self)
        }

        applyScrolling(x: x, y: scrollView.contentOffset.y)
    }

    func scrollViewDidEndScrollingAnimation(_ scrollView: UIScrollView) {
        maxXOffset = 0.0
    }

    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        if scrollView.contentOffset.x < 0 {
            scrollView.contentOffset.x = 0
            hasXGoneNegative = true
        }

        if maxXOffset < scrollView.contentOffset.x {
            checkScrollView()
            maxXOffset = scrollView.contentOffset.x
        }

        if scrollView.contentOffset.x >= swipeActionsWidth + 30 {
#if os(iOS)
            let impactFeedbackGenerator = UIImpactFeedbackGenerator(style: .light)
            impactFeedbackGenerator.prepare()
            impactFeedbackGenerator.impactOccurred()
#endif
            vibrationTriggered = true
            scrollContentView.isHidden = true
        } else {
            vibrationTriggered = false
            scrollContentView.isHidden = false
        }
    }

    func setTheme(to presentationTheme: PresentationTheme) {
        let colors = presentationTheme.colors
        scrollContentView.backgroundColor = colors.background
        backgroundColor = colors.background
        titleLabel?.textColor = colors.cellTextColor
        titleLabel?.backgroundColor = backgroundColor
        sizeDescriptionLabel?.textColor = colors.cellDetailTextColor
        sizeDescriptionLabel?.backgroundColor = backgroundColor
        lastPlayedLabel.backgroundColor = backgroundColor
        newIndicator.tintColor = colors.orangeUI
        titleNewIndicator.tintColor = colors.orangeUI
        dragIndicatorImageView.tintColor = colors.cellDetailTextColor
        updateMediaGroupIndicator()
    }

    static func getDefaultConstant() -> CGFloat {
        return isIpad ? 72.0 : 56.0
    }

    func update(audiotrack: VLCMLMedia) {
        var trackNumber: String = ""
        if let model = delegate?.mediaCollectionViewCellGetModel() as? CollectionModel,
           let mediaCollection = model.mediaCollection as? VLCMLAlbum,
           !mediaCollection.isUnknownAlbum(),
           let media = media as? VLCMLMedia {
            trackNumber = String(describing: media.trackNumber) + ". "
        }

        let displayTrackNumber: Bool = !UserDefaults.standard.bool(forKey: kVLCAudioLibraryHideTrackNumbers)
        titleLabel.text = displayTrackNumber ? trackNumber + audiotrack.title() : audiotrack.title()
        accessibilityLabel = audiotrack.accessibilityText(editing: false)
        var descriptionText = audiotrack.albumTrackArtistName()
        if let albumTitle = audiotrack.album?.title, !albumTitle.isEmpty {
            descriptionText += " · " + albumTitle
        }

        thumbnailView.layer.cornerRadius = MediaCollectionViewCell.thumbnailCornerRadius
        thumbnailView.setImage(audiotrack.thumbnailImage(), placeholderName: audiotrack.placeholderName())
        thumbnailView.isHidden = false
        animationImageView.isHidden = true
        animationImageView.stopAnimating()
        isMediaBeingPlayed = false

        let textColor: UIColor
        if delegate is QueueViewController {
            textColor = QueueViewController.queueTextColor
        } else {
            textColor = PresentationTheme.current.colors.cellTextColor
        }
        lastPlayedLabel.isHidden = true

        titleLabel.textColor = isMediaBeingPlayed ? PresentationTheme.current.colors.orangeUI : textColor

        if isEditing {
            sizeDescriptionLabel.text = String(format: "%@ · %@", descriptionText, audiotrack.formatSize())
        } else {
            sizeDescriptionLabel.text = descriptionText
        }

        dynamicFontSizeChange()

        scrollView.isScrollEnabled = true

        if lastPlayed {
            handleLastPlayed()
        }

        updateSizeDescriptionLabelConstraint()
        updateLabelsViewContraint()
    }

    func setNowPlaying(_ isNowPlaying: Bool) {
        isMediaBeingPlayed = isNowPlaying && playbackService.mediaPlayerState != .stopped

        let textColor = (delegate is QueueViewController) ? QueueViewController.queueTextColor : PresentationTheme.current.colors.cellTextColor

        if isMediaBeingPlayed && !UIAccessibility.isReduceMotionEnabled {
            animateCurrentlyPlayingState()
        } else {
            animationImageView.stopAnimating()
            animationImageView.isHidden = true
            thumbnailView.isHidden = false
        }

        titleLabel.textColor = isMediaBeingPlayed ? PresentationTheme.current.colors.orangeUI : textColor
        dynamicFontSizeChange()
    }

    func animateCurrentlyPlayingState() {
        if !isMediaBeingPlayed {
            return
        }

        let orangeColor: UIColor = PresentationTheme.current.colors.orangeUI
        let playingAnimation = generateAnimation(with: "playing-animation-", color: orangeColor)
        let pauseAnimation = generateAnimation(with: "pause-animation-", color: orangeColor)

        thumbnailView.isHidden = true
        animationImageView.isHidden = false

        if playbackService.isPlaying {
            animationImageView.animationImages = playingAnimation
            animationImageView.animationDuration = 1.2
            animationImageView.animationRepeatCount = 0
            animationImageView.image = animationImageView.animationImages?.first
            animationImageView.startAnimating()
        } else {
            animationImageView.stopAnimating()
            animationImageView.animationImages = pauseAnimation
            animationImageView.animationDuration = 0.8
            animationImageView.animationRepeatCount = 1
            animationImageView.image = animationImageView.animationImages?.first
            animationImageView.startAnimating()
            animationImageView.image = pauseAnimation.last
        }
    }

    func update(album: VLCMLAlbum) {
        lastPlayedLabel.isHidden = true
        showsTitleNewIndicator = album.showsNewBadge
        titleLabel.text = album.albumName()
        accessibilityLabel = album.accessibilityText(editing: false)
        sizeDescriptionLabel.text = album.albumArtistName()
        thumbnailView.layer.cornerRadius = MediaCollectionViewCell.thumbnailCornerRadius
        thumbnailView.setImage(album.thumbnail(), placeholderName: album.placeholderName())
        scrollView.isScrollEnabled = true
        updateSizeDescriptionLabelConstraint()
    }

    func update(artist: VLCMLArtist) {
        lastPlayedLabel.isHidden = true
        thumbnailView.layer.masksToBounds = true
        thumbnailView.layer.cornerRadius = thumbnailView.frame.size.width / 2.0
        titleLabel.text = artist.artistName()
        accessibilityLabel = artist.accessibilityText()
        let numberOfAlbums = artist.albumsCount()
        sizeDescriptionLabel.text = numberOfAlbums == 0 ? artist.numberOfTracksString() :
        String(format: "%@ · %@", artist.numberOfAlbumsString(), artist.numberOfTracksString())
        thumbnailView.setImage(artist.thumbnail(), placeholderName: artist.placeholderName())
        scrollView.isScrollEnabled = true
        updateSizeDescriptionLabelConstraint()
    }

    func update(media: VLCMLMedia) {
        titleLabel.text = media.title()
        accessibilityLabel = media.accessibilityText(editing: false)
        thumbnailView.layer.cornerRadius = MediaCollectionViewCell.thumbnailCornerRadius
        thumbnailView.setImage(media.thumbnailImage(), placeholderName: media.placeholderName())
        lastPlayedLabel.isHidden = true
        showsNewIndicator = media.showsNewBadge

        if lastPlayed {
            handleLastPlayed()
        }

        if isEditing {
            sizeDescriptionLabel.text = String(format: "%@ · %@", media.mediaDuration(), media.formatSize())
        } else if delegate?.mediaCollectionViewCellGetModel() is HistoryModel,
                  media.nbSubscriptions() > 0,
                  let show = media.linkedSubscriptions(with: .default, desc: false)?.first {
            sizeDescriptionLabel.text = show.name
        } else {
            sizeDescriptionLabel.text = media.mediaDuration()
        }
        scrollView.isScrollEnabled = true

        updateSizeDescriptionLabelConstraint()
        updateLabelsViewContraint()
    }

    // Indicating the currentlyPlayingMedia value when choosing actions like "play," "play next in queue," and "append to queue" is necessary because the playbackService.isPlaying value doesn't update immediately.
    // This delay causes the reloadData() call to be ineffective in hiding the last played label.
    func update(folder: VLCMLFolder) {
        titleLabel.text = folder.displayName
        scrollView.isScrollEnabled = false
        lastPlayedLabel.isHidden = true
        thumbnailView.layer.cornerRadius = MediaCollectionViewCell.thumbnailCornerRadius

        let symbolConfiguration = UIImage.SymbolConfiguration(weight: .thin)
        thumbnailView.image = UIImage(systemName: "folder", withConfiguration: symbolConfiguration)
        thumbnailView.tintColor = PresentationTheme.current.colors.orangeUI

        thumbnailView.backgroundColor = .clear

        sizeDescriptionLabel.text = folder.folderDescriptionString()
    }

    override func update(folderLocation location: VLCMLFolder.Location) {
        accessibilityValue = location.accessibilityValue
        let symbolConfiguration = UIImage.SymbolConfiguration(weight: .thin)
        thumbnailView.contentMode = .scaleAspectFit
        thumbnailView.image = UIImage(systemName: location.symbolName, withConfiguration: symbolConfiguration)
    }

    func update(playlist: VLCMLPlaylist) {
        lastPlayedLabel.isHidden = true
        dragIndicatorImageView.isHidden = false

        let isCurrentlyPlayingPlaylist = UserDefaults.standard.bool(forKey: kVLCIsCurrentlyPlayingPlaylist)
        let shouldDisplayLastPlayedText = lastPlayed && ((!playbackService.isPlaying && playbackService.currentlyPlayingMedia == nil) || !isCurrentlyPlayingPlaylist)

        titleLabel.text = playlist.name
        accessibilityLabel = playlist.accessibilityText()

        let metadata = playlist.numberOfTracksString() + " · " + playlist.durationString()
        if shouldDisplayLastPlayedText {
            let lastPlayedText = NSLocalizedString("LAST_PLAYED_PLAYLIST_LABEL_TITLE", comment: "")
            let fullString = "\(lastPlayedText) · \(metadata)"

            let attributedString = NSMutableAttributedString(string: fullString)
            let lastPlayedRange = (fullString as NSString).range(of: lastPlayedText)

            attributedString.addAttribute(.foregroundColor, value: PresentationTheme.current.colors.orangeUI, range: lastPlayedRange)
            attributedString.addAttribute(.font, value: UIFont.preferredFont(forTextStyle: .subheadline).semibolded, range: lastPlayedRange)

            sizeDescriptionLabel.attributedText = attributedString
        } else {
            sizeDescriptionLabel.text = metadata
        }

        thumbnailView.layer.cornerRadius = MediaCollectionViewCell.thumbnailCornerRadius
        thumbnailView.setImage(playlist.thumbnail(), placeholderName: playlist.placeholderName())
        dragIndicatorImageView.image = UIImage(named: "disclosureChevron")
        dragIndicatorImageView.tintColor = PresentationTheme.current.colors.orangeUI
        scrollView.isScrollEnabled = true
        updateSizeDescriptionLabelConstraint()
    }

    func update(mediaGroup: VLCMLMediaGroup) {
        if mediaGroup.nbTotalMedia() == 1 && !mediaGroup.userInteracted() {
            guard let media = mediaGroup.media(of: .unknown)?.first else {
                assertionFailure("EditActions: rename: Failed to retrieve media.")
                return
            }

            update(media: media)
            return
        }

        sizeDescriptionLabel.text = String(format: "%@ · %@", mediaGroup.numberOfTracksString(), mediaGroup.mediaDuration())
        titleLabel.text = mediaGroup.title()
        accessibilityLabel = mediaGroup.accessibilityText()

        thumbnailView.layer.cornerRadius = MediaCollectionViewCell.thumbnailCornerRadius
        thumbnailView.setImage(mediaGroup.thumbnail(), placeholderName: mediaGroup.placeholderName())
        dragIndicatorImageView.image = UIImage(named: "disclosureChevron")
        dragIndicatorImageView.tintColor = PresentationTheme.current.colors.orangeUI

        lastPlayedLabel.isHidden = true
        dragIndicatorImageView.isHidden = false
        scrollView.isScrollEnabled = true
        updateSizeDescriptionLabelConstraint()
    }

    func update(genre: VLCMLGenre) {
        lastPlayedLabel.isHidden = true
        titleLabel.text = genre.name
        accessibilityLabel = genre.accessibilityText()

        thumbnailView.layer.cornerRadius = MediaCollectionViewCell.thumbnailCornerRadius
        thumbnailView.setImage(genre.thumbnail(), placeholderName: genre.placeholderName())
        sizeDescriptionLabel.text = genre.numberOfTracksString()
        scrollView.isScrollEnabled = false
        updateSizeDescriptionLabelConstraint()
    }

    func showCheckmark(_ show: Bool) {
        let checkmarkWidth = checkboxImageView.frame.size.width
        let constant: CGFloat

        if show {
            constant = 10.0
        } else {
            constant = -checkmarkWidth
        }

        scrollViewLeadingConstraint.constant = constant
    }

    override func prepareForReuse() {
        super.prepareForReuse()
        isEditing = false
        lastPlayed = false
        ignoreThemeDidChange = false
        titleLabel.text = ""
        titleLabel.labelize = enableMarquee
        accessibilityLabel = ""
        accessibilityValue = nil
        mediaGroupIndicator = nil
        sizeDescriptionLabel.text = ""
        sizeDescriptionLabel.labelize = enableMarquee
        thumbnailView.contentMode = .scaleAspectFill
        thumbnailView.setImage(nil, placeholderName: nil)
        thumbnailView.isHidden = false
        animationImageView.stopAnimating()
        animationImageView.animationImages = nil
        animationImageView.image = nil
        animationImageView.isHidden = true
        isMediaBeingPlayed = false
        checkboxImageView.isHidden = true
        showCheckmark(false)
        selectionOverlay.isHidden = true
        dragIndicatorImageView.image = UIImage(named: "list")
        dragIndicatorImageView.isHidden = true
        enableScrollView()
        hideEnqueueButton()
    }

    // MARK: - Private methods

    private func setupScrollView() {
        scrollView.delegate = self
        scrollView.showsVerticalScrollIndicator = false
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.isUserInteractionEnabled = true
    }

    private func setupGestureRecognizer() {
        let mediaTapGesture = UITapGestureRecognizer(target: self, action: #selector(mediaTapped(_:)))
        scrollContentView.addGestureRecognizer(mediaTapGesture)

        // Add tap gesture recognizer to disable the item selection when tapping on the drag image view
        let tapGestureRecognizer = UITapGestureRecognizer(target: self, action: nil)
        dragIndicatorImageView.addGestureRecognizer(tapGestureRecognizer)
        dragIndicatorImageView.isUserInteractionEnabled = true
    }

    @objc private func mediaTapped(_ sender: UITapGestureRecognizer) {
        if sender.state == .ended {
            delegate?.mediaCollectionViewCellMediaTapped(in: self)
        }
    }

    private func updateSwipeActions() {
        if scrollView.isScrollEnabled && enqueueDelegate != nil && !isEmptyCollection {
            enqueueButton.isHidden = false
            enqueueButtonWidth.constant = MediaCollectionViewCell.enqueueButtonDefaultWidth
        } else {
            hideEnqueueButton()
        }
    }

    private func hideEnqueueButton() {
        enqueueButton.isHidden = true
        enqueueButtonWidth.constant = 0.0
    }

    private func checkScrollView() {
        if let cell = delegate?.mediaCollectionViewCellGetScrolledCell() {
            if cell != self && cell.isDeleteDisplayed {
                cell.resetScrollView()
                delegate?.mediaCollectionViewCellSetScrolledCellIndex(of: cell)
            }
        }
    }

    @objc fileprivate func themeDidChange() {
        guard !ignoreThemeDidChange else { return }

        let theme: PresentationTheme
        if delegate is QueueViewController {
            theme = PresentationTheme.darkTheme
        } else {
            theme = PresentationTheme.current
        }

        setTheme(to: theme)
    }

    @objc fileprivate func dynamicFontSizeChange() {
        lastPlayedLabel.font = UIFont.preferredCustomFont(forTextStyle: .footnote).semibolded
        titleLabel.font = isMediaBeingPlayed ? UIFont.preferredFont(forTextStyle: .title3).bolded : UIFont.preferredFont(forTextStyle: .title3)
        sizeDescriptionLabel.font = UIFont.preferredFont(forTextStyle: .subheadline)
        updateMediaGroupIndicator()
    }

    private func generateAnimation(with imageName: String, color: UIColor) -> [UIImage] {
        var animation: [UIImage] = []
        var index: Int = 1
        while let image = UIImage(named: imageName + String(describing: index))?.withRenderingMode(.alwaysTemplate) {
            let coloredImage = image.imageWithTint(tint: color)
            animation.append(coloredImage)
            index += 1
        }
        return animation
    }

    private func updateSizeDescriptionLabelConstraint() {
        if lastPlayedLabel.isHidden {
            let newIndicatorWidth = showsNewIndicator
                ? newIndicator.intrinsicContentSize.width + BaseCollectionViewCell.newIndicatorSpacing
                : 0
            sizeDescriptionLabelTrailingConstraint.constant = lastPlayedLabel.intrinsicContentSize.width - newIndicatorWidth
        } else {
            sizeDescriptionLabelTrailingConstraint.constant = defaultTrailingConstant
        }
    }

    private func updateLabelsViewContraint() {
        let padding: CGFloat = 10.0

        if dragIndicatorImageView.isHidden {
            labelsViewTrailingConstraint.constant = padding
        } else {
            labelsViewTrailingConstraint.constant = dragIndicatorImageView.frame.size.width + padding
        }
    }

    // MARK: - Buttons handlers

    @IBAction func deleteButtonPressed(_ sender: Any) {
        delegate?.mediaCollectionViewCellHandleDelete(of: self)
        resetScrollView()
    }

    @IBAction func enqueueButtonPressed(_ sender: Any) {
        enqueueDelegate?.mediaCollectionViewCellHandleEnqueue(of: self)
        resetScrollView()
    }

    // MARK: - Class methods

    override class func numberOfColumns(for width: CGFloat, safeAreaInsets: UIEdgeInsets) -> CGFloat {
        if width <= LayoutWidth.compact.rawValue {
            return 1
        } else if width <= LayoutWidth.regular.rawValue {
            return 2
        } else {
            return 3
        }
    }

    override class func cellSizeForWidth(_ width: CGFloat, safeAreaInsets: UIEdgeInsets) -> CGSize {
        let numberOfCells: CGFloat = numberOfColumns(for: width, safeAreaInsets: safeAreaInsets)

        // We have the number of cells and we always have numberofCells + 1 interItemPadding spaces.
        //
        // edgePadding-interItemPadding-[Cell]-interItemPadding-[Cell]-interItemPadding-edgePadding
        //

        let overallWidth = (numberOfCells == 1) ? width - edgePadding : width - (2 * edgePadding)
        let overallCellWidthWithoutPadding = overallWidth - (numberOfCells + 1) * interItemPadding
        let cellWidth = max(floor(overallCellWidthWithoutPadding / numberOfCells), 1)

        let titleHeight = UIFont.preferredFont(forTextStyle: .title3).lineHeight
        let subtitleHeight = UIFont.preferredFont(forTextStyle: .subheadline).lineHeight

        let finalHeight = titleHeight + subtitleHeight + edgePadding + interItemPadding * 2

        return CGSize(width: cellWidth, height: finalHeight)
    }

    // MARK: - Handle Last Played label

    func handleLastPlayed() {
        let isCurrentlyPlayingPlaylist = UserDefaults.standard.bool(forKey: kVLCIsCurrentlyPlayingPlaylist)
        let shouldDisplayLastPlayedLabel = (!playbackService.isPlaying && playbackService.currentlyPlayingMedia == nil) || !isCurrentlyPlayingPlaylist
        lastPlayedLabel.isHidden = !shouldDisplayLastPlayedLabel
        if shouldDisplayLastPlayedLabel {
            showsNewIndicator = false
        }
        dragIndicatorImageView.isHidden = true
    }

    func showMediaGroup(named mediaGroupName: String) {
        mediaGroupIndicator = MediaGroupIndicator(description: sizeDescriptionLabel.text ?? "",
                                                  mediaGroupName: mediaGroupName)
        updateMediaGroupIndicator()

        let mediaGroupAccessibilityText = String(format: NSLocalizedString("IN_MEDIA_GROUP", comment: ""),
                                                 mediaGroupName)
        accessibilityLabel = [accessibilityLabel, mediaGroupAccessibilityText]
            .compactMap { $0 }
            .joined(separator: ", ")
    }

    private func updateMediaGroupIndicator() {
        guard let mediaGroupIndicator = mediaGroupIndicator else {
            return
        }

        let description = NSMutableAttributedString(string: mediaGroupIndicator.description + " · ")

        let font = sizeDescriptionLabel.font ?? UIFont.preferredFont(forTextStyle: .subheadline)
        let symbolConfiguration = UIImage.SymbolConfiguration(font: font, scale: .small)
        if let groupImage = UIImage(systemName: "square.stack", withConfiguration: symbolConfiguration)?
            .withTintColor(sizeDescriptionLabel.textColor, renderingMode: .alwaysOriginal) {
            description.append(NSAttributedString(attachment: NSTextAttachment(image: groupImage)))
            description.append(NSAttributedString(string: " "))
        }
        description.append(NSAttributedString(string: mediaGroupIndicator.mediaGroupName))
        description.addAttributes([.font: font, .foregroundColor: sizeDescriptionLabel.textColor as Any],
                                  range: NSRange(location: 0, length: description.length))
        sizeDescriptionLabel.attributedText = description
    }
}
