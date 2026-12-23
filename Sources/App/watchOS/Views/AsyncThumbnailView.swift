//
//  AsyncThumbnailView.swift
//  VLC-watchOS
//
//  Created by Timmy Nguyen on 12/20/26.
//  Copyright © 2026 VideoLAN. All rights reserved.
//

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
