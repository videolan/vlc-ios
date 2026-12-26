/*****************************************************************************
 * VLCWatchMLAlbum.swift
 * VLC for watchOS
 *****************************************************************************
 * Copyright (c) 2026 VideoLAN. All rights reserved.
 * $Id$
 *
 * Authors: Timmy Nguyen <timmypass21 # gmail.com>
 *
 * Refer to the COPYING file of the official project for license.
 *****************************************************************************/

import Foundation

// Wrapper around VLCMLAlbum to be used in SwiftUI view
struct VLCWatchMLAlbum: VLCWatchMLObject {
    let id: VLCMLIdentifier
    let title: String
    var thumbnail: URL?
    let albumArtistName: String?
    let placeholderName: String
    let numberOfTracksString: String
    let duration: String

    let _album: VLCMLAlbum

    init(_ album: VLCMLAlbum) {
        self._album = album
        self.id = album.identifier()
        self.title = album.title
        self.albumArtistName = album.albumArtistName()
        self.placeholderName = album.placeholderName()
        self.numberOfTracksString = album.numberOfTracksString()
        let duration = VLCTime(number: NSNumber(value: album.duration()))
        self.duration = String(describing: duration)
    }

    func tracks() -> [VLCMLMedia] {
        return _album.tracks ?? []
    }
}

extension VLCWatchMLAlbum: VLCWatchMLCellItem { }

// Used for NavigationDestination
extension VLCWatchMLAlbum: Hashable { }
