/*****************************************************************************
 * SeasonalTheming.swift
 * VLC for iOS
 *****************************************************************************
 * Copyright (c) 2026 VideoLAN. All rights reserved.
 * $Id$
 *
 * Author: Felix Paul Kühne <fkuehne # videolan.org>
 *
 * Refer to the COPYING file of the official project for license.
 *****************************************************************************/

import Foundation

@objc(VLCSeasonalTheming)
class SeasonalTheming: NSObject {

    @objc static func coneImageName(forDarkTheme darkTheme: Bool) -> String {
        let dayOfYear = Calendar(identifier: .gregorian).ordinality(of: .day, in: .year, for: Date()) ?? 0
        let isChristmas = dayOfYear >= 354
        if #available(iOS 27.0, visionOS 27.0, *) {
            if isChristmas {
                return darkTheme ? "VLC27-christmas-dark-512" : "VLC27-christmas-512"
            }
            return darkTheme ? "VLCCone27-dark-512x512" : "VLCCone27-512x512"
        }
        if isChristmas {
            return darkTheme ? "VLC26-christmas-dark-512" : "VLC26-christmas-512"
        }
        return darkTheme ? "VLCCone26-dark-512x512" : "VLCCone26-512x512"
    }
}
