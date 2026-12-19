/*****************************************************************************
 * ControlPlayerView.swift
 * VLC for iOS
 *****************************************************************************
 * Copyright (c) 2026 VideoLAN. All rights reserved.
 * $Id$
 *
 * Authors: David Neacsu <neacsudavid287 # gmail.com>
 *
 * Refer to the COPYING file of the official project for license.
 *****************************************************************************/

import SwiftUI
import WatchKit

struct ControlPlayerView: View {
    @AppStorage("showAlbumArtwork") private var showAlbumArtwork: Bool = true
    @EnvironmentObject var playerController: ControlPlayerViewController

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
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink {
                        ExtrasControlPlayerView()
                    } label: {
                        Image(systemName: "ellipsis")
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
            .background {
                GeometryReader { geometry in
                    AsyncImage(url: playerController.nowPlayingArtworkURL) { image in
                        image
                            .resizable()
                            .scaledToFill()
                    } placeholder: {
                        Color.clear
                    }
                    .frame(
                        width: geometry.size.width,
                        height: geometry.size.height
                    )
                    .clipped()
                    .overlay {
                        Rectangle()
                            .fill(.ultraThinMaterial)
                    }
                }
                .ignoresSafeArea()
            }
        }
    }
}
