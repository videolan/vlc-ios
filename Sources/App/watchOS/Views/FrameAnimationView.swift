/*****************************************************************************
 * FrameAnimationView.swift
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

struct FrameAnimationView: View {
    let frames: [Image]
    var frameDuration: TimeInterval = 0.10

    @State private var startDate = Date()

    var body: some View {
        if !frames.isEmpty {
            TimelineView(
                .periodic(from: startDate, by: frameDuration)
            ) { context in
                let elapsed = context.date.timeIntervalSince(startDate)
                let index = Int(elapsed / frameDuration) % frames.count

                frames[index]
                    .resizable()
                    .scaledToFit()
            }
        }
    }
}

