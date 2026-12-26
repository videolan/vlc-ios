/*****************************************************************************
 * TrackCellView.swift
 * VLC for watchOS
 *****************************************************************************
 * Copyright (c) 2026 VideoLAN. All rights reserved.
 * $Id$
 *
 * Authors: Timmy Nguyen <timmypass21 # gmail.com>
 *
 * Refer to the COPYING file of the official project for license.
 *****************************************************************************/

import SwiftUI

struct TrackCellView: View {
    static let playingAnimation: [Image] = generateAnimation(with: "playing-animation-", color: UIColor(.accent))
    static let pauseAnimation: [Image] = generateAnimation(with: "pause-animation-", color: UIColor(.accent))

    let title: String
    let artistName: String
    let thumbnail: URL?
    let trackNumber: Int
    let showTrackNumber: Bool   // If true, display track number instead of thumbnail
    let isDownloaded: Bool
    let isCurrentlyPlayingMedia: Bool
    let isPlaying: Bool
    let placeholderName: String

    @Binding var hasPlayedPauseAnimation: Bool

    var thumbnailSize: CGFloat {
        showTrackNumber ? 28 : 42
    }

    var body: some View {
        MediaCellView(
            titleView: titleView,
            subtitleView: subtitleView,
            thumbnailView: thumbnailView,
            thumbnailWidth: thumbnailSize,
            thumbnailHeight: thumbnailSize
        )
    }

    private var titleView: some View {
        Text(title)
            .lineLimit(1)
    }

    private var subtitleView: some View {
        HStack(spacing: 2) {
            if !isDownloaded {
                Image("Downloads")
                    .renderingMode(.original)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 20, height: 20)
            }
            Text(artistName)
                .lineLimit(1)
                .foregroundStyle(.secondary)
                .font(.caption)
        }
    }

    @ViewBuilder
    private var thumbnailView: some View {
        if isCurrentlyPlayingMedia {
            if isPlaying {
                FrameAnimationView(frames: TrackCellView.playingAnimation)
            } else {
                OneShotFrameAnimationView(
                    frames: TrackCellView.pauseAnimation,
                    hasPlayedAnimation: $hasPlayedPauseAnimation
                )
            }
        } else if showTrackNumber {
            Text("\(trackNumber)")
                .font(.system(.headline, weight: .semibold))
                .foregroundStyle(.secondary)
        } else {
            AsyncThumbnailView(thumbnail: thumbnail, placeholderName: placeholderName, artworkSide: 42)
        }
    }

    private static func generateAnimation(with imageName: String, color: UIColor) -> [Image] {
        var animation: [UIImage] = []
        var index: Int = 1
        while let image = UIImage(named: imageName + String(describing: index))?.withRenderingMode(.alwaysTemplate) {
            let coloredImage = image.imageWithTint(tint: color)
            animation.append(coloredImage)
            index += 1
        }
        return animation.map { Image(uiImage: $0) }
    }
}
