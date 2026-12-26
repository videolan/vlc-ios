/*****************************************************************************
 * TextOnlyPlayerView.swift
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

struct TextOnlyPlayerView: View {
    @EnvironmentObject var nowPlayingController: NowPlayingController
    @AppStorage("showAlbumName") private var showAlbumName: Bool = true

    var title: String {
        guard let nowPlayingTitle = nowPlayingController.nowPlayingTitle else { return "-" }
        return nowPlayingTitle
    }

    var artist: String {
        guard let nowPlayingArtist = nowPlayingController.nowPlayingArtist else { return "-" }
        return nowPlayingArtist
    }

    var albumName: String {
        guard let nowPlayingAlbum = nowPlayingController.nowPlayingAlbum else { return "-" }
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
                progress: nowPlayingController.playbackPosition,
                elapsedTime: nowPlayingController.elapsedTime,
                totalTime: nowPlayingController.totalTime,
                isPlaying: nowPlayingController.isPlaying
            )

            Spacer()
        }

    }
}
