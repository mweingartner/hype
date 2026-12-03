import AppKit
import HypeCore

@MainActor
final class MusicInstrumentPopupHostNSView: NSView {
    var onInstrumentChange: ((String) -> Void)?

    private let popup = NSPopUpButton()
    private var isApplying = false

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        buildUI()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        buildUI()
    }

    func apply(part: Part) {
        isApplying = true
        populateIfNeeded()
        let resolved = MusicInstrumentCatalog.resolve(part.musicInstrumentName).name
        if let item = popup.itemArray.first(where: { ($0.representedObject as? String) == resolved }) {
            popup.select(item)
        } else {
            popup.selectItem(at: 0)
        }
        toolTip = "Choose the instrument this control uses when it plays notes."
        isApplying = false
    }

    private func buildUI() {
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
        // Frame-based sizing (not Auto Layout) so the popup always fills the
        // host immediately, even before a layout pass, and stays clickable.
        popup.translatesAutoresizingMaskIntoConstraints = true
        popup.autoresizingMask = [.width, .height]
        popup.frame = bounds
        popup.controlSize = .small
        popup.font = .systemFont(ofSize: 11)
        popup.target = self
        popup.action = #selector(instrumentChanged)
        addSubview(popup)
        populateIfNeeded()
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    /// The whole host rect belongs to the popup: the canvas only routes a
    /// browse-mode click here when it lands inside the instrument picker, so
    /// return the button itself and let AppKit open its menu.
    override func hitTest(_ point: NSPoint) -> NSView? {
        guard !isHidden, alphaValue > 0, frame.contains(point) else { return nil }
        return popup
    }

    private func populateIfNeeded() {
        guard popup.numberOfItems != MusicInstrumentCatalog.instruments.count else { return }
        popup.removeAllItems()
        for instrument in MusicInstrumentCatalog.instruments {
            popup.addItem(withTitle: instrument.isPercussion ? "\(instrument.name) (Drums)" : instrument.name)
            popup.lastItem?.representedObject = instrument.name
        }
    }

    @objc private func instrumentChanged() {
        guard !isApplying,
              let instrument = popup.selectedItem?.representedObject as? String else {
            return
        }
        onInstrumentChange?(instrument)
    }
}
