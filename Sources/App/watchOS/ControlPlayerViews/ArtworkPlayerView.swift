/*****************************************************************************
 * ArtworkPlayerView.swift
 * VLC for iOS
 *****************************************************************************
 * Copyright (c) 2026 VideoLAN. All rights reserved.
 * $Id$
 *
 * Authors: Timmy Nguyen <timmypass21 # gmail.com>
 *
 * Refer to the COPYING file of the official project for license.
 *****************************************************************************/

import SwiftUI

struct ArtworkPlayerView: View {
    @EnvironmentObject var playerController: ControlPlayerViewController
    @AppStorage("showAlbumName") private var showAlbumName: Bool = true
    let artworkSide: CGFloat

    var title: String {
        guard let nowPlayingTitle = playerController.nowPlayingTitle else { return "-" }
        return nowPlayingTitle
    }

    var artistAlbumName: String {
        guard let nowPlayingArtist = playerController.nowPlayingArtist else { return "-" }
        if showAlbumName,
           let album = playerController.nowPlayingAlbum {
            return nowPlayingArtist + " · " + album
        } else {
            return nowPlayingArtist
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            AsyncThumbnailView(
                thumbnail: playerController.nowPlayingArtworkURL,
                placeholderName: playerController.currentMedia?.placeholderName() ?? "",
                artworkSide: artworkSide
            )

            Spacer()

            MarqueeText(text: title, font: .headline)
                .fontWeight(.semibold)
            MarqueeText(text: artistAlbumName, font: .subheadline)
                .foregroundStyle(.secondary)

            Spacer()

            CompactProgressBarView(
                progress: playerController.playbackPosition,
                elapsedTime: playerController.elapsedTime,
                totalTime: playerController.totalTime,
                isPlaying: playerController.isPlaying
            )
            
            Spacer()
        }
    }
}
