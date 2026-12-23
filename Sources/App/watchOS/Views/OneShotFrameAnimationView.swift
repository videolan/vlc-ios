/*****************************************************************************
 * OneShotFrameAnimationView.swift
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

struct OneShotFrameAnimationView: View {
    let frames: [Image]
    var frameDuration: TimeInterval = 0.10

    @State private var currentFrameIndex = 0
    @Binding var hasPlayedAnimation: Bool

    var body: some View {
        if !frames.isEmpty {
            frames[min(currentFrameIndex, frames.count - 1)]
                .resizable()
                .scaledToFit()
                .task {
                    guard !hasPlayedAnimation else {
                        // If this animation was played already, show last frame instead of playing animation
                        currentFrameIndex = frames.count - 1
                        return
                    }

                    // Mark as played so recreating the row won't replay animation
                    hasPlayedAnimation = true

                    let delay = UInt64(max(frameDuration, 0.001) * 1_000_000_000)
                    let nextFrame = min(currentFrameIndex + 1, frames.count)

                    for index in nextFrame..<frames.count {
                        do {
                            try await Task.sleep(nanoseconds: delay)
                        } catch {
                            return
                        }

                        currentFrameIndex = index
                    }
                }
        }
    }
}
