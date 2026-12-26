/*****************************************************************************
 * ArtworkPlayerView.swift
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

struct ArtworkPlayerView: View {
    @EnvironmentObject var nowPlayingController: NowPlayingController
    @AppStorage("showAlbumName") private var showAlbumName: Bool = true
    let artworkSide: CGFloat

    var title: String {
        guard let nowPlayingTitle = nowPlayingController.nowPlayingTitle else { return "-" }
        return nowPlayingTitle
    }

    var artistAlbumName: String {
        guard let nowPlayingArtist = nowPlayingController.nowPlayingArtist else { return "-" }
        if showAlbumName,
           let album = nowPlayingController.nowPlayingAlbum {
            return nowPlayingArtist + " · " + album
        } else {
            return nowPlayingArtist
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            AsyncThumbnailView(
                thumbnail: nowPlayingController.nowPlayingArtworkURL,
                placeholderName: nowPlayingController.currentMedia?.placeholderName() ?? "",
                artworkSide: artworkSide
            )

            Spacer()

            MarqueeText(text: title, font: .headline)
                .fontWeight(.semibold)
            MarqueeText(text: artistAlbumName, font: .subheadline)
                .foregroundStyle(.secondary)

            Spacer()

            CompactProgressBarView(
                progress: nowPlayingController.playbackPosition,
                elapsedTime: nowPlayingController.elapsedTime,
                totalTime: nowPlayingController.totalTime,
                isPlaying: nowPlayingController.isPlaying
            )
            
            Spacer()
        }
    }
}
