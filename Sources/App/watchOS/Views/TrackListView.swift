/*****************************************************************************
 * TrackListView.swift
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

struct TrackListView: View {
    @EnvironmentObject var nowPlayingController: NowPlayingController
    @State var hasPlayedPauseAnimation = false

    let snapshotMedias: [VLCWatchMLMedia]
    let mediaSyncIds: [MLSyncID]
    var showTrackNumber: Bool = false
    var showsSection: Bool = false
    let didTapMedia: (VLCWatchMLMedia) -> Void

    var body: some View {
        List {
            if showsSection {
                Section(NSLocalizedString("SONGS", comment: "")) {
                    trackRows
                }
            } else {
                trackRows
            }
        }
    }

    private var trackRows: some View {
        ForEach(snapshotMedias) { snapshotMedia in
            TrackCellView(
                title: snapshotMedia.title,
                artistName: snapshotMedia.artist?.artistName() ?? "",
                thumbnail: snapshotMedia.thumbnail,
                trackNumber: snapshotMedia.trackNumber,
                showTrackNumber: showTrackNumber,
                isDownloaded: snapshotMedia.isDownloaded(mediaSyncIds),
                isCurrentlyPlayingMedia: isCurrentlyPlayingMedia(snapshotMedia: snapshotMedia),
                isPlaying: nowPlayingController.isPlaying,
                placeholderName: snapshotMedia.placeholderName,
                hasPlayedPauseAnimation: $hasPlayedPauseAnimation
            )
            .onTapGesture {
                didTapMedia(snapshotMedia)
            }
        }
    }

    private func isCurrentlyPlayingMedia(snapshotMedia: VLCWatchMLMedia) -> Bool {
        guard let mediaId = mediaSyncIds.first(where: { $0.iphoneMediaId == snapshotMedia.id})?.watchMediaId
        else { return false }

        return nowPlayingController.playbackService.currentlyPlayingLibraryMedia?.identifier() == mediaId
    }
}
