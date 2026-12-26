/*****************************************************************************
 * PlayAlbumView.swift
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

struct PlayAlbumView: View {
    @EnvironmentObject var router: WatchNavigationRouter
    @EnvironmentObject var nowPlayingController: NowPlayingController

    let snapshotAlbum: VLCWatchMLAlbum
    let albumsSyncIds: [MLSyncID]
    let didTapPlayPauseAlbum: (VLCWatchMLAlbum) -> Void

    var body: some View {
        GeometryReader { geometry in
            VStack(spacing: 0) {
                AsyncThumbnailView(thumbnail: snapshotAlbum.thumbnail, placeholderName: snapshotAlbum.placeholderName, artworkSide: geometry.size.width * 0.4)

                Spacer()

                MarqueeText(text: snapshotAlbum.title, font: .headline)
                    .fontWeight(.semibold)
                MarqueeText(text: snapshotAlbum.albumArtistName ?? "", font: .subheadline)
                    .foregroundStyle(.secondary)
                Spacer()
            }
            .padding()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .artworkBackground(url: snapshotAlbum.thumbnail)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    router.path.append(WatchRoute.nowPlaying)
                } label: {
                    RadioPlayingAnimationView(isPlaying: nowPlayingController.isPlaying)
                        .scaleEffect(0.6)
                }
            }

            ToolbarItemGroup(placement: .bottomBar) {
                Button {
                    didTapPlayPauseAlbum(snapshotAlbum)
                } label: {
                    Image(systemName: isAlbumCurrentlyPlaying ?  "pause.fill" : "play.fill")
                }

                VStack {
                    Text(snapshotAlbum.numberOfTracksString)
                    Text(snapshotAlbum.duration)
                }
                .foregroundStyle(.secondary)
                .font(.caption)

                Button {
                    // TODO: Add playlist to queue
                    // Hold to long press context menu for cells?
                    // Rearrange cells
                } label: {
                    Image(systemName: "ellipsis")
                }
            }
        }
    }

    var isAlbumCurrentlyPlaying: Bool {
        guard let albumId = albumsSyncIds.first(where: { $0.iphoneMediaId == snapshotAlbum.id })?.watchMediaId else { return false }
        return nowPlayingController.isPlaying && nowPlayingController.playbackService.currentlyPlayingLibraryMedia?.album?.identifier() == albumId
    }
}
