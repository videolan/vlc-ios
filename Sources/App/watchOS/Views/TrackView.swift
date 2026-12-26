/*****************************************************************************
 * TrackView.swift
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

struct TrackView: View {
    @EnvironmentObject var router: WatchNavigationRouter
    @EnvironmentObject var nowPlayingController: NowPlayingController
    @ObservedObject var tracksViewModel: TracksViewModel
    let mediaSyncIds: [MLSyncID]

    var body: some View {
        TrackListView(
            snapshotMedias: tracksViewModel.snapshotMedias,
            mediaSyncIds: mediaSyncIds,
            didTapMedia: { snapshotMedia in
                guard let mediaId = mediaSyncIds.first(where: { $0.iphoneMediaId == snapshotMedia.id })?.watchMediaId
                else { return }
                tracksViewModel.play(mediaID: mediaId)
            }
        )
        .navigationTitle(NSLocalizedString("SONGS", comment: ""))
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    router.path.append(WatchRoute.nowPlaying)
                } label: {
                    RadioPlayingAnimationView(isPlaying: nowPlayingController.isPlaying)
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
