/*****************************************************************************
 * AlbumModel.swift
 *
 * Copyright © 2018 VLC authors and VideoLAN
 * Copyright © 2018 Videolabs
 *
 * Authors: Soomin Lee <bubu@mikan.io>
 *
 * Refer to the COPYING file of the official project for license.
 *****************************************************************************/

class AlbumModel: AudioCollectionModel {
    typealias MLType = VLCMLAlbum

    var sortModel = SortModel([.alpha, .artist, .duration, .releaseDate, .insertionDate, .lastPlaybackDate, .playCount])

    var observable = VLCObservable<MediaLibraryBaseModelObserver>()

    var fileArrayLock = NSRecursiveLock()
    var files = [VLCMLAlbum]()

    private var artist: VLCMLArtist? = nil

    #if !os(watchOS)
    var cellType: BaseCollectionViewCell.Type {
        return UserDefaults.standard.bool(forKey: "\(kVLCAudioLibraryGridLayout)\(name)") ? MediaGridCollectionCell.self : MediaCollectionViewCell.self
    }
    #endif

    var medialibrary: MediaLibraryService

    var name: String = "ALBUMS"

    var indicatorName: String = NSLocalizedString("ALBUMS", comment: "")

    var currentPage = 0
    var hasMorePages = true
    var isLoading = false

    required init(medialibrary: MediaLibraryService) {
        self.medialibrary = medialibrary
        medialibrary.observable.addObserver(self)
    }

    init(medialibrary: MediaLibraryService, artist: VLCMLArtist) {
        self.medialibrary = medialibrary
        self.artist = artist
        fileArrayLock.lock()
        defer { fileArrayLock.unlock() }
        files = artist.albums() ?? []
        hasMorePages = false
        medialibrary.observable.addObserver(self)
    }

    func append(_ item: VLCMLAlbum) {
        fileArrayLock.lock()
        defer { fileArrayLock.unlock() }
        files.append(item)
    }

    func fetchPage(offset: Int, limit: Int) -> [VLCMLAlbum] {
        var albums: [VLCMLAlbum] = []
        if let artist = artist {
            medialibrary.albums(sortingCriteria: sortModel.currentSort,
                                desc: sortModel.desc,
                                items: UInt32(limit),
                                offset: UInt32(offset)).forEach { album in
                if let albumArtist = album.albumArtist?.artistName(),
                   albumArtist == artist.artistName() {
                    albums.append(album)
                }
            }
        } else {
            albums = medialibrary.albums(sortingCriteria: sortModel.currentSort,
                                                 desc: sortModel.desc,
                                                 items: UInt32(limit),
                                                 offset: UInt32(offset))
        }

        return albums
    }
}

// MARK: - Search
extension VLCMLAlbum: SearchableMLModel {
    func contains(_ searchString: String) -> Bool {
        var matches = false

        matches = matches || search(searchString, in: title)
        matches = matches || search(searchString, in: String(releaseYear()))
        matches = matches || search(searchString, in: shortSummary)
        matches = matches || search(searchString, in: albumArtist?.name ?? "")

        return matches
    }
}

// MARK: - MediaLibraryObserver

extension AlbumModel: MediaLibraryObserver {
    func medialibrary(_ medialibrary: MediaLibraryService, didAddAlbums albums: [VLCMLAlbum]) {
        fileArrayLock.lock()
        defer { fileArrayLock.unlock() }
        albums.forEach({ append($0) })
        observable.notifyObservers {
            $0.mediaLibraryBaseModelReloadView()
        }
    }

    func medialibrary(_ medialibrary: MediaLibraryService,
                      didModifyAlbumsWithIds albumsIds: [NSNumber]) {
        defer {
            fileArrayLock.unlock()
        }
        var albums = [VLCMLAlbum]()

        albumsIds.forEach() {
            guard let safeAlbum = medialibrary.medialib.album(withIdentifier: $0.int64Value)
                else {
                    return
            }
            albums.append(safeAlbum)
        }

        fileArrayLock.lock()
        files = swapModels(with: albums)
        observable.notifyObservers {
            $0.mediaLibraryBaseModelReloadView()
        }
    }

    func medialibrary(_ medialibrary: MediaLibraryService, didDeleteAlbumsWithIds albumsIds: [NSNumber]) {
        defer {
            fileArrayLock.unlock()
        }
        fileArrayLock.lock()
        files.removeAll {
            albumsIds.contains(NSNumber(value: $0.identifier()))
        }
        observable.notifyObservers {
            $0.mediaLibraryBaseModelReloadView()
        }
    }

    func medialibraryDidStartRescan() {
        fileArrayLock.lock()
        defer { fileArrayLock.unlock() }
        resetPagination()
    }
}

extension VLCMLAlbum: MediaCollectionModel {
    func sortModel() -> SortModel? {
        return SortModel([.alpha, .trackID, .duration, .releaseDate])
    }

    func files(with criteria: VLCMLSortingCriteria,
               desc: Bool = false) -> [VLCMLMedia]? {
        return tracks(with: criteria, desc: desc)
    }

    func title() -> String {
        return albumArtistName()
    }

    func placeholderName() -> String {
        return albumName()
    }
}

extension VLCMLAlbum {

    func numberOfTracksString() -> String {
        let trackCount = numberOfTracks()
        let tracksString = trackCount > 1 ? NSLocalizedString("TRACKS", comment: "") : NSLocalizedString("TRACK", comment: "")
        return String(format: tracksString, locale: Locale.current, trackCount)
    }

    func albumName() -> String {
        if isUnknownAlbum() || title.isEmpty {
            return NSLocalizedString("UNKNOWN_ALBUM", comment: "")
        }
        return title
    }

    func albumArtistName() -> String {
        guard let artist = albumArtist else {
            return NSLocalizedString("UNKNOWN_ARTIST", comment: "")
        }
        return artist.artistName()
    }

    var showsNewBadge: Bool {
        guard VLCAppCoordinator.sharedInstance().mediaLibraryService.isPlaybackHistoryEnabled else {
            return false
        }
        return tracks?.allSatisfy { $0.isNew } ?? false
    }

    func accessibilityText(editing: Bool) -> String? {
        if editing {
            return albumName() + " " + albumArtistName() + " " + numberOfTracksString()
        }
        return albumName() + " " + albumArtistName() + (showsNewBadge ? " " + NSLocalizedString("NEW", comment: "") : "")
    }
}
