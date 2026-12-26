/*****************************************************************************
 * AlbumDetailView.swift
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

struct AlbumDetailView: View {
    @EnvironmentObject var router: WatchNavigationRouter
    @EnvironmentObject var nowPlayingController: NowPlayingController
    @StateObject var albumDetailViewModel: AlbumDetailViewModel
    let mlSyncState: MLSyncState

    init(album: VLCWatchMLAlbum, mlSyncState: MLSyncState) {
        self._albumDetailViewModel = StateObject(wrappedValue: AlbumDetailViewModel(snapshotAlbum: album))
        self.mlSyncState = mlSyncState
    }

    var body: some View {
        TabView {
            PlayAlbumView(
                snapshotAlbum: albumDetailViewModel.snapshotAlbum,
                albumsSyncIds: mlSyncState.albumsSyncIds
            ) { snapshotAlbum in
                guard let albumId = mlSyncState.albumsSyncIds.first(where: { $0.iphoneMediaId == snapshotAlbum.id })?.watchMediaId
                else { return }
                albumDetailViewModel.playPauseAlbum(albumId: albumId)
            }

            TrackListView(
                snapshotMedias: albumDetailViewModel.snapshotMedias,
                mediaSyncIds: mlSyncState.mediaSyncIds,
                showTrackNumber: true,
                didTapMedia: { snapshotMedia in
                    guard let mediaId = mlSyncState.mediaSyncIds.first(where: { $0.iphoneMediaId == snapshotMedia.id })?.watchMediaId
                    else { return }
                    albumDetailViewModel.play(mediaID: mediaId)
                }
            )
            .artworkBackground(url: albumDetailViewModel.snapshotAlbum.thumbnail)
            .navigationTitle {
                Text(albumDetailViewModel.snapshotAlbum.title)
                    .font(.headline)
                    .foregroundStyle(.white)
            }
        }
        .tabViewStyle(.verticalPage)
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
            guard albumDetailViewModel.isFirstLoad else { return }
            albumDetailViewModel.loadData(mlSyncState: mlSyncState)
        }
    }
}
