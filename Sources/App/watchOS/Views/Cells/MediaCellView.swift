/*****************************************************************************
 * MediaListView.swift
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

protocol VLCWatchMLCellItem {
    var placeholderName: String { get }
}

struct MediaCellView<Title: View, Subtitle: View, Thumbnail: View>: View {
    let titleView: Title
    let subtitleView: Subtitle
    let thumbnailView: Thumbnail

    var thumbnailWidth: CGFloat = 42
    var thumbnailHeight: CGFloat = 42

    var body: some View {
        HStack(spacing: 8) {
            thumbnailView
                .frame(width: thumbnailWidth, height: thumbnailHeight)

            VStack(alignment: .leading, spacing: 0) {
                titleView
                subtitleView
            }
        }
    }
}
