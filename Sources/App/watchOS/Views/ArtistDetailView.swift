/*****************************************************************************
 * ArtistDetailView.swift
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

struct ArtistDetailView: View {
    @EnvironmentObject var router: WatchNavigationRouter
    @EnvironmentObject var nowPlayingController: NowPlayingController
    @StateObject var artistDetailViewModel: ArtistDetailViewModel
    let mlSyncState: MLSyncState
    let didTapAlbum: (VLCWatchMLAlbum) -> Void

    @State var hasPlayedPauseAnimation = false

    init(artist: VLCWatchMLArtist, mlSyncState: MLSyncState, didTapAlbum: @escaping (VLCWatchMLAlbum) -> Void) {
        _artistDetailViewModel = StateObject(wrappedValue: ArtistDetailViewModel(snapshotArtist: artist))
        self.mlSyncState = mlSyncState
        self.didTapAlbum = didTapAlbum
    }

    var body: some View {
        TabView {
            if artistDetailViewModel.snapshotArtist.albumsCount > 0 {
                List {
                    Section(NSLocalizedString("ALBUMS", comment: "")) {
                        ForEach(artistDetailViewModel.snapshotAlbums) { album in
                            AlbumCellView(album: album)
                                .onTapGesture {
                                    didTapAlbum(album)
                                }
                        }
                    }
                }
            }

            TrackListView(
                snapshotMedias: artistDetailViewModel.snapshotMedias,
                mediaSyncIds: mlSyncState.mediaSyncIds,
                showsSection: true
            ) { snapshotMedia in
                guard let mediaId = mlSyncState.mediaSyncIds
                    .first(where: { $0.iphoneMediaId == snapshotMedia.id })?.watchMediaId
                else { return }
                artistDetailViewModel.play(mediaID: mediaId)
            }
        }
        .navigationTitle(artistDetailViewModel.snapshotArtist.name)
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
            guard artistDetailViewModel.isFirstLoad else { return }
            artistDetailViewModel.loadData(mlSyncState: mlSyncState)
        }
    }
}
