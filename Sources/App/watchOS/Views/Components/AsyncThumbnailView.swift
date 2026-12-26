/*****************************************************************************
 * AsyncThumbnailView.swift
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

struct AsyncThumbnailView: View {
    let thumbnail: URL?
    let placeholderName: String
    var artworkSide: CGFloat = 42

    var body: some View {
        AsyncImage(url: thumbnail) { image in
            image
                .resizable()
                .scaledToFill()
        } placeholder: {
            ZStack {
                Color(uiColor: VLCPlaceholderArtwork.backgroundColor(forName: placeholderName))
                Text(VLCPlaceholderArtwork.initials(forName: placeholderName))
                    .font(.system(size: VLCPlaceholderArtwork.fontSize(forSide: artworkSide), weight: .heavy))
                    .foregroundStyle(Color(uiColor: VLCPlaceholderArtwork.foregroundColor(forName: placeholderName)))
            }
        }
        .frame(width: artworkSide, height: artworkSide)
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }
}
