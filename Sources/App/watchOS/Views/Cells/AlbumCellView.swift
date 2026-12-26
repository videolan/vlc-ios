/*****************************************************************************
 * AlbumCellView.swift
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

struct AlbumCellView: View {
    let album: VLCWatchMLAlbum

    var body: some View {
        MediaCellView(
            titleView: titleView,
            subtitleView: subtitleView,
            thumbnailView: thumbnailView
        )
    }

    private var titleView: some View {
        Text(album.title)
            .lineLimit(1)
    }

    private var subtitleView:  some View {
        Text(album.albumArtistName ?? "")
            .lineLimit(1)
            .foregroundStyle(.secondary)
            .font(.caption)
    }

    private var thumbnailView: some View {
        AsyncThumbnailView(thumbnail: album.thumbnail, placeholderName: album.placeholderName, artworkSide: 42)
    }
}
