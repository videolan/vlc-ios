/*****************************************************************************
 * ExtrasControlPlayerView.swift
 * VLC for iOS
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

struct ExtrasControlPlayerView: View  {
    @StateObject var playerController = ControlPlayerViewController.shared
    @StateObject var radioController = RadioController.shared
    @Binding var hasPlayedPauseAnimation: Bool

    var body: some View {
        List {
            if let station = playerController.nowPlayingRadioStation {
                Button {
                    radioController.toggleFavorites(station)
                } label: {
                    HStack {
                        Text(NSLocalizedString("FAVORITES", comment: ""))
                            .font(.headline)
                        
                        Spacer()
                        Text(radioController.isFavorite(station) ?
                             NSLocalizedString("ON", comment: "") :
                                NSLocalizedString("OFF", comment: "")
                        )
                        .font(.headline)
                    }
                }
            }

            HStack {
                Button {
                    playerController.changeRepeatMode()
                } label: {
                    Image(systemName: playerController.repeatMode.imageName)
                        .font(.system(size: 24))
                        .frame(width: 32, height: 32)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .contentShape(Rectangle())
                }
                .liquidGlassStyle(RoundedRectangle(cornerRadius: 12))

                Button {
                    playerController.toggleShuffle()
                } label: {
                    Image(systemName: "shuffle")
                        .font(.system(size: 24))
                        .foregroundStyle(playerController.shuffle ? .accent : .secondary)
                        .frame(width: 32, height: 32)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .contentShape(Rectangle())
                }
                .liquidGlassStyle(RoundedRectangle(cornerRadius: 12))
            }
            .frame(height: 44)
            .frame(maxWidth: .infinity)
            .buttonStyle(.plain)
            .listRowBackground(Color.clear)

            Section("Queue") {
                ForEach(Array(playerController.nextInQueue.enumerated()), id: \.offset) { index, media in
                    Button {
                        playerController.skipTrack(index)
                    } label: {
                        TrackCellView(
                            title: media.title,
                            artistName: media.artist?.artistName() ?? "",
                            trackNumber: 1,
                            thumbnail: media.thumbnail(),
                            showTrackNumber: false,
                            isDownloaded: true,
                            isCurrentlyPlayingMedia: playerController.playbackService.currentlyPlayingLibraryMedia?.identifier() == media.identifier(),
                            isPlaying: playerController.isPlaying,
                            placeholderName: media.placeholderName(),
                            hasPlayedPauseAnimation: $hasPlayedPauseAnimation
                        )
                    }
                }
            }
        }
        .listSectionSpacing(.compact)
    }
}
