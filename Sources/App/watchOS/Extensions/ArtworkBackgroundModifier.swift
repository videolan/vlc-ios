/*****************************************************************************
 * ArtworkBackgroundModifier.swift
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

struct ArtworkBackgroundModifier: ViewModifier {
    let artworkURL: URL?

    func body(content: Content) -> some View {
        content
            .background {
                GeometryReader { geometry in
                    AsyncImage(url: artworkURL) { image in
                        image
                            .resizable()
                            .scaledToFill()
                    } placeholder: {
                        Color.clear
                    }
                    .frame(
                        width: geometry.size.width,
                        height: geometry.size.height
                    )
                    .clipped()
                    .overlay {
                        Rectangle()
                            .fill(.ultraThinMaterial)
                    }
                }
                .ignoresSafeArea()
            }
    }
}

extension View {
    func artworkBackground(url: URL?) -> some View {
        modifier(ArtworkBackgroundModifier(artworkURL: url))
    }
}
