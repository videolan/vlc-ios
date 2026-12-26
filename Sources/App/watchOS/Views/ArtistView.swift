/*****************************************************************************
 * ArtistView.swift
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

struct ArtistView: View {
    @EnvironmentObject var router: WatchNavigationRouter
    @EnvironmentObject var nowPlayingController: NowPlayingController
    @ObservedObject var artistsViewModel: ArtistsViewModel
    let mlSyncState: MLSyncState

    var body: some View {
        ArtistListView(snapshotArtists: artistsViewModel.snapshotArtists) { artist in
            router.path.append(artist)
        }
        .navigationTitle(NSLocalizedString("ARTISTS", comment: ""))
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
            guard artistsViewModel.isFirstLoad else { return }
            artistsViewModel.loadData(artistSyncIds: mlSyncState.artistSyncIds)
        }
    }
}
