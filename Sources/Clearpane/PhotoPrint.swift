import AppKit
import ViewerCore

enum PhotoPrintScaling: Int, CaseIterable {
    case fitToPage = 0
    case fillPage = 1
    case actualSize = 2
    case custom = 3

    var localizedTitle: String {
        switch self {
        case .fitToPage: return L10n.string(.printScaleFitToPage)
        case .fillPage: return L10n.string(.printScaleFillPage)
        case .actualSize: return L10n.string(.printScaleActualSize)
        case .custom: return L10n.string(.printScaleCustom)
        }
    }
}

@MainActor
final class PhotoPrintSettings {
    var scaling: PhotoPrintScaling = .fitToPage
    /// Custom scale percentage relative to Fit-to-Page (10...400%).
    var customPercent: Double = 75
    var centerOnPage: Bool = true
}

@MainActor
final class PhotoPrintView: NSView {
    private let image: CGImage
    private let settings: PhotoPrintSettings
    private let fallbackPrintInfo: NSPrintInfo

    init(image: CGImage, settings: PhotoPrintSettings, printInfo: NSPrintInfo) {
        self.image = image
        self.settings = settings
        self.fallbackPrintInfo = printInfo
        super.init(frame: NSRect(origin: .zero, size: printInfo.paperSize))
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is unsupported") }

    private var activePrintInfo: NSPrintInfo {
        NSPrintOperation.current?.printInfo ?? fallbackPrintInfo
    }

    func computeDrawRect(for printInfo: NSPrintInfo) -> (clipRect: CGRect, drawRect: CGRect) {
        let paperRect = NSRect(origin: .zero, size: printInfo.paperSize)
        let printable = printInfo.imageablePageBounds.intersection(paperRect)
        let imgW = CGFloat(image.width)
        let imgH = CGFloat(image.height)
        guard imgW > 0, imgH > 0, paperRect.width > 0, paperRect.height > 0 else {
            return (paperRect, .zero)
        }

        // Symmetrical printable box centered on the physical sheet so Fit-to-Page is truly centered.
        let safeRect: CGRect
        if !printable.isEmpty && settings.centerOnPage {
            let marginX = max(0, max(printable.minX - paperRect.minX, paperRect.maxX - printable.maxX))
            let marginY = max(0, max(printable.minY - paperRect.minY, paperRect.maxY - printable.maxY))
            let inset = paperRect.insetBy(dx: marginX, dy: marginY)
            safeRect = inset.isEmpty ? printable : inset
        } else {
            safeRect = printable.isEmpty ? paperRect : printable
        }

        let fitScale = min(safeRect.width / imgW, safeRect.height / imgH)
        let drawSize: CGSize
        switch settings.scaling {
        case .fitToPage:
            drawSize = CGSize(width: imgW * fitScale, height: imgH * fitScale)
        case .fillPage:
            let fillScale = max(paperRect.width / imgW, paperRect.height / imgH)
            drawSize = CGSize(width: imgW * fillScale, height: imgH * fillScale)
        case .actualSize:
            drawSize = CGSize(width: imgW, height: imgH)
        case .custom:
            let factor = CGFloat(max(0.10, min(4.0, settings.customPercent / 100.0)))
            drawSize = CGSize(width: imgW * fitScale * factor, height: imgH * fitScale * factor)
        }

        let origin: CGPoint
        if settings.centerOnPage {
            origin = CGPoint(
                x: paperRect.midX - drawSize.width / 2,
                y: paperRect.midY - drawSize.height / 2
            )
        } else {
            origin = CGPoint(
                x: safeRect.minX,
                y: safeRect.maxY - drawSize.height
            )
        }
        return (paperRect, CGRect(origin: origin, size: drawSize))
    }

    func formattedOutputSize(for printInfo: NSPrintInfo) -> String {
        let (_, drawRect) = computeDrawRect(for: printInfo)
        guard drawRect.width > 0, drawRect.height > 0 else { return "" }
        // 1 AppKit point = 1/72 inch = 25.4/72 mm
        let pointsToCm = 2.54 / 72.0
        let usesMetric = Locale.current.measurementSystem == .metric
        if usesMetric {
            let w = drawRect.width * pointsToCm
            let h = drawRect.height * pointsToCm
            return String(format: "%.1f × %.1f cm", w, h)
        } else {
            let w = drawRect.width / 72.0
            let h = drawRect.height / 72.0
            return String(format: "%.1f × %.1f in", w, h)
        }
    }

    func refreshForPrintInfo() {
        let info = activePrintInfo
        setFrameSize(info.paperSize)
        needsDisplay = true
    }

    override func knowsPageRange(_ range: NSRangePointer) -> Bool {
        range.pointee = NSRange(location: 1, length: 1)
        return true
    }

    override func rectForPage(_ page: Int) -> NSRect {
        NSRect(origin: .zero, size: activePrintInfo.paperSize)
    }

    override func locationOfPrintRect(_ rect: NSRect) -> NSPoint {
        .zero
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        let (clipRect, drawRect) = computeDrawRect(for: activePrintInfo)
        guard !drawRect.isEmpty, !clipRect.isEmpty else { return }

        context.saveGState()
        context.clip(to: clipRect)
        context.interpolationQuality = .high
        context.draw(image, in: drawRect)
        context.restoreGState()
    }
}

@MainActor
final class PrintAccessoryViewController: NSViewController, NSPrintPanelAccessorizing {
    private let settings: PhotoPrintSettings
    private weak var printView: PhotoPrintView?

    /// Observed by NSPrintPanel via `keyPathsForValuesAffectingPreview()` so every change refreshes the live preview.
    @objc dynamic var previewRevision: Int = 0

    private let scalingLabel = NSTextField(labelWithString: "")
    private let scalingPopup = NSPopUpButton(frame: .zero, pullsDown: false)
    private let customLabel = NSTextField(labelWithString: "")
    private let customSlider = NSSlider(value: 75, minValue: 10, maxValue: 400, target: nil, action: nil)
    private let customValueLabel = NSTextField(labelWithString: "75%")
    private let centerCheckbox = NSButton(checkboxWithTitle: "", target: nil, action: nil)
    private let sizeReadoutLabel = NSTextField(labelWithString: "")

    init(settings: PhotoPrintSettings, printView: PhotoPrintView) {
        self.settings = settings
        self.printView = printView
        super.init(nibName: nil, bundle: nil)
        self.title = L10n.string(.printTitle)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is unsupported") }

    override func loadView() {
        let container = NSView(frame: NSRect(x: 0, y: 0, width: 340, height: 128))

        scalingLabel.stringValue = L10n.string(.printScalingLabel)
        scalingLabel.font = .systemFont(ofSize: 13)
        scalingLabel.alignment = .right

        for mode in PhotoPrintScaling.allCases {
            scalingPopup.addItem(withTitle: mode.localizedTitle)
            scalingPopup.lastItem?.tag = mode.rawValue
        }
        scalingPopup.selectItem(withTag: settings.scaling.rawValue)
        scalingPopup.target = self
        scalingPopup.action = #selector(scalingChanged)

        customLabel.stringValue = L10n.string(.printCustomPercentLabel)
        customLabel.font = .systemFont(ofSize: 13)
        customLabel.alignment = .right

        customSlider.isContinuous = true
        customSlider.doubleValue = settings.customPercent
        customSlider.target = self
        customSlider.action = #selector(customSliderChanged)

        customValueLabel.font = .monospacedDigitSystemFont(ofSize: 12, weight: .regular)
        customValueLabel.textColor = .secondaryLabelColor
        customValueLabel.alignment = .right
        customValueLabel.stringValue = "\(Int(settings.customPercent.rounded()))%"

        centerCheckbox.title = L10n.string(.printCenterOnPage)
        centerCheckbox.state = settings.centerOnPage ? .on : .off
        centerCheckbox.target = self
        centerCheckbox.action = #selector(centerChanged)

        sizeReadoutLabel.font = .monospacedDigitSystemFont(ofSize: 11, weight: .regular)
        sizeReadoutLabel.textColor = .secondaryLabelColor

        let customRow = NSStackView(views: [customSlider, customValueLabel])
        customRow.orientation = .horizontal
        customRow.spacing = 8
        customRow.alignment = .centerY

        let grid = NSGridView(views: [
            [scalingLabel, scalingPopup],
            [customLabel, customRow],
            [NSView(), centerCheckbox],
            [NSView(), sizeReadoutLabel],
        ])
        grid.rowSpacing = 8
        grid.columnSpacing = 10
        grid.column(at: 0).xPlacement = .trailing
        grid.column(at: 1).xPlacement = .leading
        grid.translatesAutoresizingMaskIntoConstraints = false

        container.addSubview(grid)
        NSLayoutConstraint.activate([
            grid.topAnchor.constraint(equalTo: container.topAnchor, constant: 14),
            grid.bottomAnchor.constraint(equalTo: container.bottomAnchor, constant: -14),
            grid.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 18),
            grid.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -18),
            scalingPopup.widthAnchor.constraint(greaterThanOrEqualToConstant: 200),
            customSlider.widthAnchor.constraint(equalToConstant: 145),
            customValueLabel.widthAnchor.constraint(greaterThanOrEqualToConstant: 44),
        ])

        updateCustomControlsVisibility()
        updateSizeReadout()
        self.view = container
    }

    private func updateCustomControlsVisibility() {
        let isCustom = settings.scaling == .custom
        customLabel.isEnabled = isCustom
        customSlider.isEnabled = isCustom
        customValueLabel.textColor = isCustom ? .labelColor : .tertiaryLabelColor
    }

    private func updateSizeReadout() {
        guard let printView else {
            sizeReadoutLabel.stringValue = ""
            return
        }
        let info = (representedObject as? NSPrintInfo) ?? NSPrintOperation.current?.printInfo ?? NSPrintInfo.shared
        sizeReadoutLabel.stringValue = printView.formattedOutputSize(for: info)
    }

    private func notifyPreviewChanged() {
        printView?.refreshForPrintInfo()
        updateSizeReadout()
        willChangeValue(forKey: "previewRevision")
        previewRevision &+= 1
        didChangeValue(forKey: "previewRevision")
    }

    @objc private func scalingChanged() {
        guard let tag = scalingPopup.selectedItem?.tag,
              let mode = PhotoPrintScaling(rawValue: tag) else { return }
        settings.scaling = mode
        updateCustomControlsVisibility()
        notifyPreviewChanged()
    }

    @objc private func customSliderChanged() {
        let rounded = (customSlider.doubleValue / 5.0).rounded() * 5.0
        settings.customPercent = rounded
        customSlider.doubleValue = rounded
        customValueLabel.stringValue = "\(Int(rounded))%"
        notifyPreviewChanged()
    }

    @objc private func centerChanged() {
        settings.centerOnPage = centerCheckbox.state == .on
        notifyPreviewChanged()
    }

    func keyPathsForValuesAffectingPreview() -> Set<String> {
        ["previewRevision"]
    }

    func localizedSummaryItems() -> [[NSPrintPanel.AccessorySummaryKey: String]] {
        let value: String
        if settings.scaling == .custom {
            value = "\(settings.scaling.localizedTitle) (\(Int(settings.customPercent.rounded()))%)"
        } else {
            value = settings.scaling.localizedTitle
        }
        return [[
            .itemName: L10n.string(.printScalingLabel),
            .itemDescription: value,
        ]]
    }
}
