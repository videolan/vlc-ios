/*****************************************************************************
 * TrackView.swift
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

struct TrackView: View {
    @ObservedObject var tracksViewModel: TracksViewModel
    var mediaSyncIds: [MLSyncID]
    @EnvironmentObject var router: WatchNavigationRouter
    @EnvironmentObject var playerController: ControlPlayerViewController

    var body: some View {
        TrackListView(
            snapshotMedias: tracksViewModel.snapshotMedias,
            mediaSyncIds: mediaSyncIds,
            didTapMedia: { media in
                guard let mediaId = mediaSyncIds.first(where: { $0.iphoneMediaId == media.id })?.watchMediaId else { return }
                tracksViewModel.play(mediaID: mediaId)
            }
        )
        .navigationTitle(NSLocalizedString("TRACKS_WO_COUNTER", comment: ""))
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    router.path.append(WatchRoute.nowPlaying)
                } label: {
                    RadioPlayingAnimationView(isPlaying: playerController.isPlaying)
                        .scaleEffect(0.6)
                }
            }
        }
        .onAppear {
            guard tracksViewModel.isFirstLoad else { return }
            tracksViewModel.loadData(mlSyncIds: mediaSyncIds)
        }
    }
}
