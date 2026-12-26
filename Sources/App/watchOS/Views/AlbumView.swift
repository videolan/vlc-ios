/*****************************************************************************
 * AlbumView.swift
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

struct AlbumView: View {
    @EnvironmentObject var router: WatchNavigationRouter
    @EnvironmentObject var nowPlayingController: NowPlayingController
    @ObservedObject var albumsViewModel: AlbumsViewModel
    let mlSyncState: MLSyncState

    var body: some View {
        AlbumListView(
            snapshotAlbums: albumsViewModel.snapshotAlbums,
            mediaSyncIds: mlSyncState.albumsSyncIds,
            didTapAlbum: { album in
                router.path.append(album)
            }
        )
        .navigationTitle(NSLocalizedString("ALBUMS", comment: ""))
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
            guard albumsViewModel.isFirstLoad else { return }
            albumsViewModel.loadData(albumSyncIds: mlSyncState.albumsSyncIds)
        }
    }
}
