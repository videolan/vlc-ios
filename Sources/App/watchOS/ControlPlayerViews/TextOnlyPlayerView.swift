/*****************************************************************************
 * TextOnlyPlayerView.swift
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

struct TextOnlyPlayerView: View {
    @EnvironmentObject var playerController: ControlPlayerViewController
    @AppStorage("showAlbumName") private var showAlbumName: Bool = true

    var title: String {
        guard let nowPlayingTitle = playerController.nowPlayingTitle else { return "-" }
        return nowPlayingTitle
    }

    var artist: String {
        guard let nowPlayingArtist = playerController.nowPlayingArtist else { return "-" }
        return nowPlayingArtist
    }

    var albumName: String {
        guard let nowPlayingAlbum = playerController.nowPlayingAlbum else { return "-" }
        return nowPlayingAlbum
    }

    var body: some View {
        VStack {
            Spacer()

            MarqueeText(text: title, font: .headline)
                .fontWeight(.semibold)

            MarqueeText(text: artist, font: .subheadline)

            if showAlbumName {
                MarqueeText(text: albumName, font: .caption2)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            ProgressBarView(
                progress: playerController.playbackPosition,
                elapsedTime: playerController.elapsedTime,
                totalTime: playerController.totalTime,
                isPlaying: playerController.isPlaying
            )

            Spacer()
        }

    }
}
