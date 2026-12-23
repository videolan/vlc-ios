/*****************************************************************************
 * ControlPlayerView.swift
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

struct ControlPlayerView: View {
    @AppStorage("showAlbumArtwork") private var showAlbumArtwork: Bool = true
    @EnvironmentObject var playerController: ControlPlayerViewController
    @State var isShowingExtraControls: Bool = false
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
            .artworkBackground(url: playerController.nowPlayingArtworkURL)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        isShowingExtraControls.toggle()
                    } label: {
                        Image(systemName: "list.bullet")
                    }
                }

                ToolbarItemGroup(placement: .bottomBar) {
                    Button {
                        playerController.playPrevious()
                    } label: {
                        Image(systemName: "backward.end.fill")
                    }

                    Button(action: {
                        playerController.playPause()
                    }) {
                        Image(systemName: playerController.isPlaying ? "pause.fill" : "play.fill")
                    }
                    .controlSize(.large)

                    Button {
                        playerController.playNext()
                    } label: {
                        Image(systemName: "forward.end.fill")
                    }
                }
            }
            .sheet(isPresented: $isShowingExtraControls) {
                ExtrasControlPlayerView(hasPlayedPauseAnimation: $hasPlayedPauseAnimation)
            }
        }
    }
}
