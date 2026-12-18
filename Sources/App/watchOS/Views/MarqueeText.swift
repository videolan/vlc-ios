/*****************************************************************************
 * MarqueeText.swift
 * VLC for iOS
 *****************************************************************************
 * Copyright (c) 2026 VideoLAN. All rights reserved.
 * $Id$
 *
 * Authors: David Neacsu <neacsudavid287 # gmail.com>
 *
 * Refer to the COPYING file of the official project for license.
 *****************************************************************************/

import SwiftUI

struct MarqueeText: View {
    let text: String
    @State private var marqueeOffset: CGFloat = 0

    private var titleWidth: CGFloat {
        (text as NSString).size(withAttributes: [.font: UIFont.preferredFont(forTextStyle: .headline)]).width
    }

    private var titleHeight: CGFloat {
        UIFont.preferredFont(forTextStyle: .headline).lineHeight
    }

    var body: some View {
        VStack {
            GeometryReader { geo in
                let availableWidth = geo.size.width
                let shouldAnimate = titleWidth > availableWidth

                ZStack(alignment: .center) {
                    if shouldAnimate {
                        HStack(spacing: 48) {
                            Text(text).font(.headline).fixedSize()
                            Text(text).font(.headline).fixedSize()
                        }
                        .offset(x: -marqueeOffset)
                        .frame(width: availableWidth, alignment: .leading)
                    } else {
                        Text(text)
                            .font(.headline)
                            .lineLimit(1)
                            .frame(maxWidth: .infinity, alignment: .center)
                    }
                }
//                .frame(width: availableWidth, height: titleHeight)
                .clipped()
            }
//            .frame(height: titleHeight)
            .task(id: text) {
                marqueeOffset = 0
                let band = titleWidth + 48
                while !Task.isCancelled {
                    while marqueeOffset < band {
                        try? await Task.sleep(nanoseconds: 33_000_000) // 33ms
                        if Task.isCancelled { return }
                        marqueeOffset += 1
                    }
                    marqueeOffset = 0
                    try? await Task.sleep(nanoseconds: 5_000_000_000) // 5s
                    if Task.isCancelled { return }
                }
            }
        }
    }
}
