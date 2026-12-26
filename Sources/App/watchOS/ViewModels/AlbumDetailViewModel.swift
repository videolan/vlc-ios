/*****************************************************************************
 * AlbumDetailViewModel.swift
 * VLC for watchOS
 *****************************************************************************
 * Copyright (c) 2026 VideoLAN. All rights reserved.
 * $Id$
 *
 * Authors: Timmy Nguyen <timmypass21 # gmail.com>
 *
 * Refer to the COPYING file of the official project for license.
 *****************************************************************************/

import Foundation

class AlbumDetailViewModel: ObservableObject {
    @Published var snapshotMedias: [VLCWatchMLMedia] = []
    @Published var isFirstLoad = true

    let snapshotAlbum: VLCWatchMLAlbum
    var album: VLCMLAlbum?
    var tracks: [VLCMLMedia] = []

    init(snapshotAlbum: VLCWatchMLAlbum) {
        self.snapshotAlbum = snapshotAlbum
        NotificationCenter.default.addObserver(self,
                                               selector: #selector(handleDidUpdateMLSyncState),
                                               name: .VLCDidUpdateMLSyncStateNotification,
                                               object: nil)
    }

    deinit {
        NotificationCenter.default.removeObserver(self, name: .VLCDidUpdateMLSyncStateNotification, object: nil)
    }

    func loadData(mlSyncState: MLSyncState) {
        loadTracks(mlSyncState: mlSyncState)
        loadSnapshotTracks(mlSyncState: mlSyncState)
        isFirstLoad = false
    }

    @objc func handleDidUpdateMLSyncState(_ notification: Notification) {
        guard let mlSyncState = notification.object as? MLSyncState else { return }
        loadSnapshotTracks(mlSyncState: mlSyncState)
    }

    func loadTracks(mlSyncState: MLSyncState) {
        DispatchQueue.global(qos: .userInitiated).async {
            guard let albumId = mlSyncState.albumsSyncIds.first(where: { $0.iphoneMediaId == self.snapshotAlbum.id })?.watchMediaId,
                  let album = VLCAppCoordinator.sharedInstance().mediaLibraryService.medialib.album(withIdentifier: albumId) else {
                return
            }

            self.album = album
            self.tracks = album.tracks(with: .default, desc: false) ?? []
        }
    }

    func loadSnapshotTracks(mlSyncState: MLSyncState) {
        DispatchQueue.global(qos: .userInitiated).async {
            let snapshotMedias = self.snapshotAlbum.tracks().map { VLCWatchMLMedia($0) }
            DispatchQueue.main.async {
                self.snapshotMedias = snapshotMedias
                self.loadThumbnails(snapshotMedias: snapshotMedias, mediaSyncIds: mlSyncState.mediaSyncIds)
            }
        }
    }

    func play(mediaID: VLCMLIdentifier) {
        guard let index = self.tracks.firstIndex(where: { $0.identifier() == mediaID })
        else {
            APLog("Media with id not found: \(mediaID)")
            return
        }
        
        NowPlayingController.shared.playQueue(self.tracks, startingAt: index)
    }

    func playPauseAlbum(albumId: VLCMLIdentifier) {
        let controlPlayer = NowPlayingController.shared
        let isCurrentlyPlayingAlbum =
            controlPlayer.playbackService.currentlyPlayingLibraryMedia?.album?.identifier() == albumId
        if isCurrentlyPlayingAlbum {
            controlPlayer.playPause()
        } else {
            controlPlayer.playQueue(self.tracks, startingAt: 0)
        }
    }

    private func loadThumbnails(snapshotMedias: [VLCWatchMLMedia], mediaSyncIds: [MLSyncID]) {
        for i in 0..<snapshotMedias.count {
            guard let mediaId = mediaSyncIds.first(where: { $0.iphoneMediaId == snapshotMedias[i].id })?.watchMediaId else { continue }

            guard let media = self.tracks.first(where: { $0.identifier() == mediaId }) else { continue }
            self.snapshotMedias[i].thumbnail = media.thumbnail()
        }
    }
}
