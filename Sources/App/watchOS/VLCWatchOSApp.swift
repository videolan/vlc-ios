/*****************************************************************************
 * VLCWatchOSApp.swift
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
import Combine
import WatchConnectivity
import WatchKit

final class WatchNavigationRouter: ObservableObject {
    @Published var path = NavigationPath()
}

enum WatchRoute: Hashable {
    case tracks
    case artists
    case albums
    case radio
    case nowPlaying
}

@main
struct VLCWatchOSApp: App {
    @WKApplicationDelegateAdaptor var appDelegate: VLCWatchAppDelegate

    #if targetEnvironment(simulator)
    @StateObject var mlSyncManager: DummyMLSyncManager
    #else
    @StateObject var mlSyncManager: VLCMLSyncManager
    #endif
    @StateObject var artistsViewModel: ArtistsViewModel
    @StateObject var albumsViewModel: AlbumsViewModel
    @StateObject var tracksViewModel: TracksViewModel
    @StateObject var router = WatchNavigationRouter()

    private let appCoordinator = VLCAppCoordinator.sharedInstance()

    let mediaLibraryService: MediaLibraryService

    init() {
        mediaLibraryService = VLCAppCoordinator.sharedInstance().mediaLibraryService

        #if targetEnvironment(simulator)
        let mlSyncManager = DummyMLSyncManager()
        #else
        let mlSyncManager = VLCMLSyncManager()
        #endif

        let artistsViewModel = ArtistsViewModel(medialibrary: mediaLibraryService)
        let albumsViewModel = AlbumsViewModel(medialibrary: mediaLibraryService)
        let tracksViewModel = TracksViewModel(medialibrary: mediaLibraryService)

        _mlSyncManager = StateObject(wrappedValue: mlSyncManager)
        _artistsViewModel = StateObject(wrappedValue: artistsViewModel)
        _albumsViewModel = StateObject(wrappedValue: albumsViewModel)
        _tracksViewModel = StateObject(wrappedValue: tracksViewModel)

        appDelegate.sessionDelegate.mlSyncManager = mlSyncManager
    }

    var body: some Scene {
        WindowGroup {
            VLCWatchContentView(
                mlSyncManager: mlSyncManager,
                artistsViewModel: artistsViewModel,
                albumsViewModel: albumsViewModel,
                tracksViewModel: tracksViewModel
            )
            .environmentObject(router)
        }
    }
}

// Have to create wrapper to allow protocol @ObservedObject (https://stackoverflow.com/a/59504489)
struct VLCWatchContentView<MLSyncManager>: View where MLSyncManager: ObservableMLSyncManager {
    @ObservedObject var mlSyncManager: MLSyncManager
    @ObservedObject var artistsViewModel: ArtistsViewModel
    @ObservedObject var albumsViewModel: AlbumsViewModel
    @ObservedObject var tracksViewModel: TracksViewModel

    @StateObject var nowPlayingController = NowPlayingController.shared
    @EnvironmentObject var router: WatchNavigationRouter

    @State var isShowingSettingsView = false

    var body: some View {
        NavigationStack(path: $router.path) {
            List {
                NavigationLink(value: WatchRoute.artists) {
                    HStack {
                        Image(systemName: "person.2.fill")
                            .foregroundStyle(.accent)
                            .frame(width: 24, height: 24)
                            .font(.system(size: 16))
                        Text("Artists")
                    }
                }
                NavigationLink(value: WatchRoute.albums) {
                    HStack {
                        Image(systemName: "square.stack.fill")
                            .foregroundStyle(.accent)
                            .frame(width: 24, height: 24)
                            .font(.system(size: 16))
                        Text("Albums")
                    }
                }
                NavigationLink(value: WatchRoute.tracks) {
                    HStack {
                        Image(systemName: "music.note")
                            .foregroundStyle(.accent)
                            .frame(width: 24, height: 24)
                            .font(.system(size: 16))
                        Text("Songs")
                    }
                }
                NavigationLink(value: WatchRoute.radio) {
                    HStack {
                        Image(systemName: "antenna.radiowaves.left.and.right")
                            .foregroundStyle(.accent)
                            .frame(width: 24, height: 24)
                            .font(.system(size: 16))
                        Text("Radio")
                    }
                }
            }
            .navigationDestination(for: WatchRoute.self) { route in
                switch route {
                case .tracks:
                    TrackView(
                        tracksViewModel: tracksViewModel,
                        mediaSyncIds: mlSyncManager.state.mediaSyncIds
                    )
                    .environmentObject(nowPlayingController)
                case .artists:
                    ArtistView(
                        artistsViewModel: artistsViewModel,
                        mlSyncState: mlSyncManager.state
                    )
                    .environmentObject(nowPlayingController)
                case .albums:
                    AlbumView(
                        albumsViewModel: albumsViewModel,
                        mlSyncState: mlSyncManager.state
                    )
                    .environmentObject(nowPlayingController)
                    .environmentObject(mlSyncManager)
                case .radio:
                    RadioView()
                case .nowPlaying:
                    NowPlayingView()
                        .environmentObject(nowPlayingController)
                }
            }
            .navigationTitle("Library")
            .navigationDestination(for: VLCWatchMLArtist.self) { artist in
                ArtistDetailView(
                    artist: artist,
                    mlSyncState: mlSyncManager.state,
                    didTapAlbum: { album in router.path.append(album) }
                )
                .environmentObject(router)
                .environmentObject(nowPlayingController)
            }
            .navigationDestination(for: VLCWatchMLAlbum.self) { album in
                AlbumDetailView(
                    album: album,
                    mlSyncState: mlSyncManager.state
                )
                .environmentObject(router)
                .environmentObject(nowPlayingController)
            }
            .navigationDestination(for: VLCWatchMLMedia.self) { _ in
                NowPlayingView()
                    .environmentObject(nowPlayingController)
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        isShowingSettingsView.toggle()
                    } label: {
                        Image("MenuCone")
                    }
                }

                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        router.path.append(WatchRoute.nowPlaying)
                    } label: {
                        RadioPlayingAnimationView(isPlaying: nowPlayingController.isPlaying)
                            .scaleEffect(0.6)
                    }
                }
            }
            .sheet(isPresented: $isShowingSettingsView) {
                NavigationStack {
                    SettingsView()
                }
            }
        }
    }

    /**
     Observe the activation state change and log the current state.
     */
    private func activationDidComplete(_ notification: Notification) {
        print("\(#function): activationState:\(WCSession.default.activationState.rawValue)")
    }
    /**
     Observe the reachability state change and log the current state.
     */
    private func reachabilityDidChange(_ notification: Notification) {
        print("\(#function): isReachable:\(WCSession.default.isReachable)")
    }
}

extension NotificationCenter {
    var activationDidCompletePublisher: Publishers.ReceiveOn<NotificationCenter.Publisher, DispatchQueue> {
        return publisher(for: .activationDidComplete).receive(on: .main)
    }
    var reachabilityDidChangePublisher: Publishers.ReceiveOn<NotificationCenter.Publisher, DispatchQueue> {
        return publisher(for: .reachabilityDidChange).receive(on: .main)
    }
}
