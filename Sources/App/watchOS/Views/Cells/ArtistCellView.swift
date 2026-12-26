/*****************************************************************************
 * ArtistCellView.swift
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

struct ArtistCellView: View {
    let artist: VLCWatchMLArtist

    var body: some View {
        MediaCellView(
            titleView: titleView,
            subtitleView: subtitleView,
            thumbnailView: thumbnailView
        )
    }

    private var titleView: some View {
        Text(artist.name)
            .lineLimit(1)
    }

    private var subtitleView: some View {
        Text(subtitleText)
            .lineLimit(1)
            .foregroundStyle(.secondary)
            .font(.caption)
    }

    private var thumbnailView: some View {
        AsyncThumbnailView(thumbnail: artist.thumbnail, placeholderName: artist.placeholderName, artworkSide: 42)
    }

    private var subtitleText: String {
        return artist.albumsCount == 0
            ? numberOfTracksString
            : String(format: "%@ · %@", numberOfAlbumsString, numberOfTracksString)
    }

    private var numberOfTracksString: String {
        let tracksString = artist.tracksCount == 1
            ? NSLocalizedString("TRACK", comment: "")
            : NSLocalizedString("TRACKS", comment: "")
        return String(format: tracksString, artist.tracksCount)
    }

    private var numberOfAlbumsString: String {
        let albumsString = artist.albumsCount == 1
            ? NSLocalizedString("NB_ALBUM_FORMAT", comment: "")
            : NSLocalizedString("NB_ALBUMS_FORMAT", comment: "")
        return String(format: albumsString, artist.albumsCount)
    }
}
