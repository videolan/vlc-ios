/*****************************************************************************
 * CompactProgressBarView.swift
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

struct CompactProgressBarView: View {
    var progress: Float
    var elapsedTime: VLCTime?
    var totalTime: VLCTime?
    var isPlaying: Bool

    var body: some View {
        HStack {
            Text(elapsedTime?.stringValue ?? "-")
                .font(.system(size: 10))
                .foregroundStyle(isPlaying ? Color.primary : Color.secondary)

            ProgressView(value: progress)
                .scaleEffect(x: 1, y: 0.5, anchor: .center)   // frame(height:) is ignored by ProgressView
                .foregroundStyle(isPlaying ? Color.primary : Color.secondary)
                .animation(.easeInOut, value: isPlaying)

            Text(totalTime?.stringValue ?? "-")
                .font(.system(size: 10))
                .foregroundStyle(isPlaying ? Color.primary : Color.secondary)

        }
        .animation(.easeInOut, value: isPlaying)
    }
}

