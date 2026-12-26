/*****************************************************************************
 * MarqueeText.swift
 * VLC for watchOS
 *****************************************************************************
 * Copyright (c) 2026 VideoLAN. All rights reserved.
 * $Id$
 *
 * Authors: David Neacsu <neacsudavid287 # gmail.com>
 *
 * Refer to the COPYING file of the official project for license.
 *****************************************************************************/

import SwiftUI

extension Font.TextStyle {
    var uiFont: UIFont {
        switch self {
        case .extraLargeTitle:
            return .preferredFont(forTextStyle: .extraLargeTitle)
        case .extraLargeTitle2:
            return .preferredFont(forTextStyle: .extraLargeTitle2)
        case .largeTitle:
            return .preferredFont(forTextStyle: .largeTitle)
        case .title:
            return .preferredFont(forTextStyle: .title1)
        case .title2:
            return .preferredFont(forTextStyle: .title2)
        case .title3:
            return .preferredFont(forTextStyle: .title3)
        case .headline:
            return .preferredFont(forTextStyle: .headline)
        case .subheadline:
            return .preferredFont(forTextStyle: .subheadline)
        case .body:
            return .preferredFont(forTextStyle: .body)
        case .callout:
            return .preferredFont(forTextStyle: .callout)
        case .footnote:
            return .preferredFont(forTextStyle: .footnote)
        case .caption:
            return .preferredFont(forTextStyle: .caption1)
        case .caption2:
            return .preferredFont(forTextStyle: .caption2)
        @unknown default:
            return .preferredFont(forTextStyle: .body)
        }
    }
}

struct MarqueeText: View {
    let text: String
    let font: Font.TextStyle
    @State private var marqueeOffset: CGFloat = 0

    private var titleWidth: CGFloat {
        (text as NSString).size(withAttributes: [.font: font.uiFont]).width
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
                            Text(text).font(.system(font)).fixedSize()
                            Text(text).font(.system(font)).fixedSize()
                        }
                        .offset(x: -marqueeOffset)
                        .frame(width: availableWidth, alignment: .leading)
                    } else {
                        Text(text)
                            .font(.system(font))
                            .lineLimit(1)
                            .frame(maxWidth: .infinity, alignment: .center)
                    }
                }
                .frame(width: availableWidth, height: titleHeight)
                .clipped()
            }
            .frame(height: titleHeight)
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
