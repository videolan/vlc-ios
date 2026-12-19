//
//  CompactProgressBarView.swift
//  VLC-watchOS
//
//  Created by Timmy Nguyen on 12/18/26.
//  Copyright © 2026 VideoLAN. All rights reserved.
//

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

