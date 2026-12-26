/*****************************************************************************
 * SettingsView.swift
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

enum SettingsRoute: Hashable {
    case playerAppearance
}

struct SettingsView: View {
    @State var showAlbumArtwork = false

    var body: some View {
        List {
            Section("Appearance") {
                NavigationLink(value: SettingsRoute.playerAppearance) {
                    Text("Media Player")
                }
            }
        }
        .navigationTitle("Settings")
        .navigationDestination(for: SettingsRoute.self) { route in
            switch route {
            case .playerAppearance:
                PlayerSettingsView()
            }
        }
    }
}

struct PlayerSettingsView: View {
    @AppStorage("showAlbumArtwork") private var showAlbumArtwork = true
    @AppStorage("showAlbumName") private var showAlbumName = true

    var body: some View {
        List {
            Toggle("Show album artwork", isOn: $showAlbumArtwork)
            Toggle("Show album name", isOn: $showAlbumName)
        }
        .navigationTitle("Media Player")
    }
}
