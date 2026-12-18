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
    @EnvironmentObject var playerController: ControlPlayerViewController
    @State private var marqueeOffset: CGFloat = 0

    let playerInstance = PlaybackService.sharedInstance()

    private var title: String { playerController.nowPlayingTitle}
    private var titleWidth: CGFloat {
        (title as NSString).size(withAttributes: [.font: UIFont.preferredFont(forTextStyle: .headline)]).width
    }
    private var titleHeight: CGFloat {
        UIFont.preferredFont(forTextStyle: .headline).lineHeight
    }

    var body: some View {
        VStack {
            AsyncThumbnailView(
                thumbnail: playerController.nowPlayingArtworkURL,
                placeholderName: playerController.currentMedia?.placeholderName() ?? "-",
                artworkSide: 64
            )

            MarqueeText(text: playerController.nowPlayingTitle)

            Text(playerController.nowPlayingArtist)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.85)

            ProgressBarView(
                progress: playerController.playbackPosition,
                elapsedTime: playerController.elapsedTime,
                totalTime: playerController.totalTime,
                isPlaying: playerController.isPlaying
            )

            Spacer()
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
