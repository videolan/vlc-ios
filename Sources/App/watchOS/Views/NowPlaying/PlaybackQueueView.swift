/*****************************************************************************
 * PlaybackQueueView.swift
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

struct PlaybackQueueView: View  {
    @StateObject var nowPlayingController = NowPlayingController.shared
    @StateObject var radioController = RadioController.shared
    @Binding var hasPlayedPauseAnimation: Bool

    var body: some View {
        List {
            if let station = nowPlayingController.nowPlayingRadioStation {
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
                    nowPlayingController.changeRepeatMode()
                } label: {
                    Image(nowPlayingController.repeatMode.imageName)
                        .resizable()
                        .scaledToFit()
                        .frame(width: 24, height: 24)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .contentShape(Rectangle())
                }
                .liquidGlassStyle(RoundedRectangle(cornerRadius: 12))

                Button {
                    nowPlayingController.toggleShuffle()
                } label: {
                    Image("iconShuffle")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 24, height: 24)
                        .foregroundStyle(nowPlayingController.shuffle ? .accent : .secondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .contentShape(Rectangle())
                }
                .liquidGlassStyle(RoundedRectangle(cornerRadius: 12))
            }
            .frame(height: 44)
            .frame(maxWidth: .infinity)
            .buttonStyle(.plain)
            .listRowBackground(Color.clear)

            Section("QUEUE_LABEL") {
                ForEach(Array(nowPlayingController.nextInQueue.enumerated()), id: \.offset) { index, media in
                    Button {
                        nowPlayingController.skipTrack(index)
                    } label: {
                        TrackCellView(
                            title: media.title,
                            artistName: media.artist?.artistName() ?? "",
                            thumbnail: media.thumbnail(),
                            trackNumber: Int(media.trackNumber),
                            showTrackNumber: false,
                            isDownloaded: true,
                            isCurrentlyPlayingMedia: nowPlayingController.playbackService.currentlyPlayingLibraryMedia?.identifier() == media.identifier(),
                            isPlaying: nowPlayingController.isPlaying,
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
