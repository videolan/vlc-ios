/*****************************************************************************
 * VLCRendererDiscovererManager.swift
 *
 * Copyright © 2018-2026 VLC authors and VideoLAN
 * Copyright © 2018-2026 Videolabs
 *
 * Authors: Soomin Lee <bubu@mikan.io>
 *
 * Refer to the COPYING file of the official project for license.
 *****************************************************************************/

import Network

extension Notification.Name {
    static let VLCRenderersDidChangeNotification = Notification.Name("VLCRenderersDidChangeNotification")
}

@objc protocol VLCRendererDiscovererManagerDelegate {
    @objc optional func selectedRendererItem(_ item: VLCRendererItem?)
    @objc optional func removedCurrentRendererItem(_ item: VLCRendererItem)
}

class VLCRendererDiscovererManager: NSObject {
    // Array of RendererDiscoverers(Chromecast, UPnP, ...)
    private var discoverers: [VLCRendererDiscoverer] = [VLCRendererDiscoverer]()

    @objc weak var delegate: VLCRendererDiscovererManagerDelegate?

    private let rendererButtons = NSHashTable<UIButton>.weakObjects()

    private var rendererItems = [VLCRendererItem]()

    private let pathMonitor = NWPathMonitor()
    private var localNetworkGateways: [NWEndpoint]?

    // Returns renderers of *all* discoverers
    @objc func getAllRenderers() -> [VLCRendererItem] {
        return rendererItems
    }

    @objc func start() {
        guard pathMonitor.queue == nil else {
            return
        }

        pathMonitor.pathUpdateHandler = { [weak self] path in
            self?.localNetworkPathChanged(path)
        }
        pathMonitor.start(queue: .main)
    }

    private func localNetworkPathChanged(_ path: NWPath) {
        let usesLocalNetwork = path.status == .satisfied
            && (path.usesInterfaceType(.wifi) || path.usesInterfaceType(.wiredEthernet))
        let gateways = usesLocalNetwork ? path.gateways : nil
        guard gateways != localNetworkGateways else {
            return
        }

        if localNetworkGateways != nil {
            stopDiscoverers()
        }
        localNetworkGateways = gateways
        if gateways != nil {
            startDiscoverers()
        }
    }

    private func startDiscoverers() {
        // Gather potential renderer discoverers
        guard let tmpDiscoverersDescription: [VLCRendererDiscovererDescription] = VLCRendererDiscoverer.list() else {
            APLog("VLCRendererDiscovererManager: Unable to retrieve list of VLCRendererDiscovererDescription")
            return
        }

        for discovererDescription in tmpDiscoverersDescription {
            guard let rendererDiscoverer = VLCRendererDiscoverer(name: discovererDescription.name) else {
                APLog("VLCRendererDiscovererManager: Unable to instanciate renderer discoverer with name: \(discovererDescription.name)")
                continue
            }
            rendererDiscoverer.delegate = self
            guard rendererDiscoverer.start() else {
                APLog("VLCRendererDiscovererManager: Unable to start renderer discoverer with name: \(rendererDiscoverer.name)")
                continue
            }
            discoverers.append(rendererDiscoverer)
        }
    }

    private func stopDiscoverers() {
        for discoverer in discoverers {
            discoverer.stop()
        }
        discoverers.removeAll()
        removeRendererItems(rendererItems)
    }

    private func removeRendererItems(_ items: [VLCRendererItem]) {
        rendererItems.removeAll { items.contains($0) }
        let playbackController = PlaybackService.sharedInstance()
        if let currentRenderer = playbackController.renderer, items.contains(currentRenderer) {
            playbackController.renderer = nil
            delegate?.removedCurrentRendererItem?(currentRenderer)
            for button in rendererButtons.allObjects {
                button.isSelected = false
            }
        }
        if getAllRenderers().isEmpty {
            for button in rendererButtons.allObjects {
                UIView.animate(withDuration: 0.1) {
                    button.isHidden = true
                }
            }
        }
        updateRendererButtons()
        NotificationCenter.default.post(name: .VLCRenderersDidChangeNotification, object: self)
    }

    // MARK: Renderer menu

    private func rendererMenu() -> UIMenu {
        let renderers = UIDeferredMenuElement.uncached { [weak self] completion in
            completion(self?.rendererActions() ?? [])
        }
        return UIMenu(title: NSLocalizedString("HEADER_TITLE_RENDERER", comment: ""), children: [renderers])
    }

    private func rendererActions() -> [UIMenuElement] {
        let currentRenderer = PlaybackService.sharedInstance().renderer
        return getAllRenderers().map { rendererItem in
            let isCurrentRenderer = rendererItem == currentRenderer
            return UIAction(title: rendererItem.name,
                            image: UIImage(named: "renderer"),
                            state: isCurrentRenderer ? .on : .off) { [weak self] _ in
                self?.selectRenderer(rendererItem)
            }
        }
    }

    private func updateRendererButtons() {
        let showsMenu = getAllRenderers().count > 1
        for button in rendererButtons.allObjects {
            button.showsMenuAsPrimaryAction = showsMenu
            button.contextMenuInteraction?.updateVisibleMenu { $0.replacingChildren(rendererActions()) }
        }
    }

    @objc fileprivate func selectOnlyRenderer() {
        let renderers = getAllRenderers()
        if renderers.count == 1, let rendererItem = renderers.first {
            selectRenderer(rendererItem)
        }
    }

    private func selectRenderer(_ rendererItem: VLCRendererItem) {
        //if we select the same renderer we want to disconnect
        let oldRenderer = PlaybackService.sharedInstance().renderer
        setRendererItem(rendererItem: rendererItem)
        delegate?.selectedRendererItem?(oldRenderer == rendererItem ? nil : rendererItem)
    }

    fileprivate func setRendererItem(rendererItem: VLCRendererItem) {
        let vpcRenderer = PlaybackService.sharedInstance().renderer
        var finalRendererItem: VLCRendererItem?
        var isSelected: Bool = false

        if vpcRenderer != rendererItem {
            finalRendererItem = rendererItem
            isSelected = true
        }

        PlaybackService.sharedInstance().renderer = finalRendererItem
        for button in rendererButtons.allObjects {
            button.isSelected = isSelected
        }
    }

    /// Add the given button to VLCRendererDiscovererManager.
    /// The button state will be handled by the manager.
    ///
    /// - Returns: New `UIButton`
    @objc func setupRendererButton() -> UIButton {
        let button = UIButton(frame: CGRect(x: 0, y: 0, width: 44, height: 44))
        button.isHidden = getAllRenderers().isEmpty
        button.tintColor = PresentationTheme.current.colors.orangeUI
        button.setImage(UIImage(named: "renderer"), for: .normal)
        button.setImage(UIImage(named: "rendererFull"), for: .selected)
        button.menu = rendererMenu()
        button.showsMenuAsPrimaryAction = getAllRenderers().count > 1
        button.addTarget(self, action: #selector(selectOnlyRenderer), for: .touchUpInside)
        button.accessibilityLabel = NSLocalizedString("BUTTON_RENDERER", comment: "")
        button.accessibilityHint = NSLocalizedString("BUTTON_RENDERER_HINT", comment: "")
        rendererButtons.add(button)
        return button
    }
}

// MARK: VLCRendererDiscovererDelegate

extension VLCRendererDiscovererManager: VLCRendererDiscovererDelegate {
    func rendererDiscovererItemAdded(_ rendererDiscoverer: VLCRendererDiscoverer, item: VLCRendererItem) {
        DispatchQueue.main.async {
            guard self.discoverers.contains(rendererDiscoverer) else {
                return
            }
            self.rendererItems.append(item)
            for button in self.rendererButtons.allObjects {
                UIView.animate(withDuration: 0.1) {
                    button.isHidden = false
                }
            }
            self.updateRendererButtons()
            NotificationCenter.default.post(name: .VLCRenderersDidChangeNotification, object: self)
        }
    }

    func rendererDiscovererItemDeleted(_ rendererDiscoverer: VLCRendererDiscoverer, item: VLCRendererItem) {
        DispatchQueue.main.async {
            guard self.discoverers.contains(rendererDiscoverer) else {
                return
            }
            self.removeRendererItems([item])
        }
    }
}
