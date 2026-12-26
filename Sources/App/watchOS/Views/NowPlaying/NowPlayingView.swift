/*****************************************************************************
 * NowPlayingView.swift
 * VLC for watchOS
 *****************************************************************************
 * Copyright (c) 2026 VideoLAN. All rights reserved.
 * $Id$
 *
 * Authors: David Neacsu <neacsudavid287 # gmail.com>
 *          Timmy Nguyen <timmypass21 # gmail.com>
 *
 * Refer to the COPYING file of the official project for license.
 *****************************************************************************/

import SwiftUI
import WatchKit

struct NowPlayingView: View {
    @AppStorage("showAlbumArtwork") private var showAlbumArtwork: Bool = true
    @EnvironmentObject var nowPlayingController: NowPlayingController
    @State var isShowingQueue: Bool = false
    @State var hasPlayedPauseAnimation = false

    var body: some View {
        GeometryReader { geometry in
            VStack {
                if showAlbumArtwork {
                    ArtworkPlayerView(artworkSide: geometry.size.width * 0.3)
                } else {
                    TextOnlyPlayerView()
                }
            }
            .padding(.horizontal)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .artworkBackground(url: nowPlayingController.nowPlayingArtworkURL)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        isShowingQueue.toggle()
                    } label: {
                        Image(systemName: "list.bullet")
                    }
                }

                ToolbarItemGroup(placement: .bottomBar) {
                    Button {
                        nowPlayingController.playPrevious()
                    } label: {
                        Image(systemName: "backward.end.fill")
                    }

                    Button(action: {
                        nowPlayingController.playPause()
                    }) {
                        Image(systemName: nowPlayingController.isPlaying ? "pause.fill" : "play.fill")
                    }
                    .controlSize(.large)

                    Button {
                        nowPlayingController.playNext()
                    } label: {
                        Image(systemName: "forward.end.fill")
                    }
                }
            }
            .sheet(isPresented: $isShowingQueue) {
                PlaybackQueueView(hasPlayedPauseAnimation: $hasPlayedPauseAnimation)
            }
        }
    }
}
