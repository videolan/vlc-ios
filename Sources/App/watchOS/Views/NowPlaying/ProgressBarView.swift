/*****************************************************************************
 * ProgressBarView.swift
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
import VLCKit

struct ProgressBarView: View {
    var progress: Float
    var elapsedTime: VLCTime?
    var totalTime: VLCTime?
    var isPlaying: Bool

    var body: some View {
        VStack {
            HStack {
                Text(elapsedTime?.stringValue ?? "-")
                    .font(.caption2)
                    .foregroundStyle(isPlaying ? Color.primary : Color.secondary)

                Spacer()

                Text(totalTime?.stringValue ?? "-")
                    .font(.caption2)
                    .foregroundStyle(isPlaying ? Color.primary : Color.secondary)
            }

            ProgressView(value: progress)
                .scaleEffect(x: 1, y: 0.5, anchor: .center)   // frame(height:) is ignored by ProgressView
                .foregroundStyle(isPlaying ? Color.primary : Color.secondary)
                .animation(.easeInOut, value: isPlaying)

        }
        .animation(.easeInOut, value: isPlaying)
    }
}
