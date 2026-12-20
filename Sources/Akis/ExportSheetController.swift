import AppKit
import ViewerCore

@MainActor
final class ExportSheetController: NSWindowController {
    private enum DefaultsKeys {
        static let lastFormat = "exportLastFormat"
        static let lastQuality = "exportLastQuality"
        static let lastBitDepth = "exportLastBitDepth"
    }

    private let sourceURL: URL
    private let sourceWidth: Int
    private let sourceHeight: Int
    private let supportedFormats: [ExportFormat]
    private let onConfirm: (ExportOptions) -> Void

    private var selectedFormat: ExportFormat
    private var selectedQuality: Int
    private var selectedBitDepth: ExportBitDepth
    private var selectedMaxDimension: Int? = nil

    private let titleLabel = NSTextField(labelWithString: "")
    private let subtitleLabel = NSTextField(labelWithString: "")
    private let formatLabel = NSTextField(labelWithString: "")
    private let formatSegment = NSSegmentedControl()
    private let qualityLabel = NSTextField(labelWithString: "")
    private let qualitySlider = NSSlider(value: 90, minValue: 1, maxValue: 100, target: nil, action: nil)
    private let qualityValueLabel = NSTextField(labelWithString: "90%")
    private let losslessLabel = NSTextField(labelWithString: "")
    private let bitDepthLabel = NSTextField(labelWithString: "")
    private let bitDepthSegment = NSSegmentedControl(labels: [], trackingMode: .selectOne, target: nil, action: nil)
    private let sizeLabel = NSTextField(labelWithString: "")
    private let sizePopup = NSPopUpButton(frame: .zero, pullsDown: false)
    private let outputSummaryLabel = NSTextField(labelWithString: "")
    private let cancelButton = NSButton(title: "", target: nil, action: nil)
    private let exportButton = NSButton(title: "", target: nil, action: nil)

    private var qualityRowViews: [NSView] = []
    private var bitDepthRowViews: [NSView] = []
    private var grid: NSGridView!

    private let sizePresets: [Int] = [3840, 2560, 1920, 1280]

    init(
        sourceURL: URL,
        sourceWidth: Int,
        sourceHeight: Int,
        onConfirm: @escaping (ExportOptions) -> Void
    ) {
        self.sourceURL = sourceURL
        self.sourceWidth = max(1, sourceWidth)
        self.sourceHeight = max(1, sourceHeight)
        self.onConfirm = onConfirm

        let formats = ExportFormat.supportedFormats
        self.supportedFormats = formats.isEmpty ? [.jpeg, .png, .tiff] : formats

        let storedFormat = UserDefaults.standard.string(forKey: DefaultsKeys.lastFormat).flatMap(ExportFormat.init(rawValue:))
        if let storedFormat, self.supportedFormats.contains(storedFormat) {
            self.selectedFormat = storedFormat
        } else {
            self.selectedFormat = self.supportedFormats.first ?? .jpeg
        }

        let storedQuality = UserDefaults.standard.object(forKey: DefaultsKeys.lastQuality) as? Int
        self.selectedQuality = min(100, max(1, storedQuality ?? 90))

        let storedDepth = UserDefaults.standard.object(forKey: DefaultsKeys.lastBitDepth) as? Int
        self.selectedBitDepth = ExportBitDepth(rawValue: storedDepth ?? 8) ?? .eight

        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 440, height: 270),
            styleMask: [.titled],
            backing: .buffered,
            defer: false
        )
        window.appearance = NSAppearance(named: .darkAqua)
        window.backgroundColor = NSColor(calibratedWhite: 0.11, alpha: 1)
        window.isReleasedWhenClosed = false
        super.init(window: window)
        buildUI()
        updateDynamicRows()
        updateSummary()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) is unsupported") }

    func present(on parentWindow: NSWindow) {
        guard let sheet = window else { return }
        parentWindow.beginSheet(sheet)
    }

    private func buildUI() {
        guard let content = window?.contentView else { return }

        titleLabel.stringValue = L10n.string(.exportTitle)
        titleLabel.font = .systemFont(ofSize: 15, weight: .semibold)
        titleLabel.textColor = .labelColor

        subtitleLabel.stringValue = "\(sourceURL.lastPathComponent)  ·  \(sourceWidth) × \(sourceHeight)"
        subtitleLabel.font = .monospacedDigitSystemFont(ofSize: 11.5, weight: .regular)
        subtitleLabel.textColor = .secondaryLabelColor
        subtitleLabel.lineBreakMode = .byTruncatingMiddle

        let header = NSStackView(views: [titleLabel, subtitleLabel])
        header.orientation = .vertical
        header.alignment = .leading
        header.spacing = 2
        header.translatesAutoresizingMaskIntoConstraints = false

        configureRowLabel(formatLabel, text: L10n.string(.exportFormatLabel))
        formatSegment.segmentCount = supportedFormats.count
        formatSegment.trackingMode = .selectOne
        formatSegment.segmentStyle = .rounded
        for (idx, fmt) in supportedFormats.enumerated() {
            formatSegment.setLabel(fmt.displayName, forSegment: idx)
            formatSegment.setWidth(0, forSegment: idx)
        }
        if let idx = supportedFormats.firstIndex(of: selectedFormat) {
            formatSegment.selectedSegment = idx
        }
        formatSegment.target = self
        formatSegment.action = #selector(formatChanged)

        configureRowLabel(qualityLabel, text: L10n.string(.exportQualityLabel))
        qualitySlider.isContinuous = true
        qualitySlider.doubleValue = Double(selectedQuality)
        qualitySlider.target = self
        qualitySlider.action = #selector(qualityChanged)

        qualityValueLabel.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        qualityValueLabel.textColor = .labelColor
        qualityValueLabel.alignment = .right
        qualityValueLabel.stringValue = "\(selectedQuality)%"

        losslessLabel.stringValue = L10n.string(.exportLosslessLabel)
        losslessLabel.font = .systemFont(ofSize: 12.5)
        losslessLabel.textColor = .secondaryLabelColor

        let qualityStack = NSStackView(views: [qualitySlider, qualityValueLabel, losslessLabel])
        qualityStack.orientation = .horizontal
        qualityStack.alignment = .centerY
        qualityStack.spacing = 8

        configureRowLabel(bitDepthLabel, text: L10n.string(.exportBitDepthLabel))
        bitDepthSegment.segmentCount = 2
        bitDepthSegment.setLabel(L10n.string(.exportBitDepth8), forSegment: 0)
        bitDepthSegment.setLabel(L10n.string(.exportBitDepth16), forSegment: 1)
        bitDepthSegment.selectedSegment = selectedBitDepth == .sixteen ? 1 : 0
        bitDepthSegment.target = self
        bitDepthSegment.action = #selector(bitDepthChanged)

        configureRowLabel(sizeLabel, text: L10n.string(.exportSizeLabel))
        sizePopup.addItem(withTitle: L10n.format(.exportSizeOriginalFormat, sourceWidth, sourceHeight))
        sizePopup.lastItem?.tag = 0
        let longest = max(sourceWidth, sourceHeight)
        for edge in sizePresets where edge < longest {
            sizePopup.addItem(withTitle: L10n.format(.exportSizeMaxEdgeFormat, edge))
            sizePopup.lastItem?.tag = edge
        }
        sizePopup.target = self
        sizePopup.action = #selector(sizeChanged)

        grid = NSGridView(views: [
            [formatLabel, formatSegment],
            [qualityLabel, qualityStack],
            [bitDepthLabel, bitDepthSegment],
            [sizeLabel, sizePopup],
        ])
        grid.rowSpacing = 12
        grid.columnSpacing = 12
        grid.column(at: 0).xPlacement = .trailing
        grid.column(at: 1).xPlacement = .leading
        grid.translatesAutoresizingMaskIntoConstraints = false

        qualityRowViews = [qualityLabel, qualityStack]
        bitDepthRowViews = [bitDepthLabel, bitDepthSegment]

        outputSummaryLabel.font = .monospacedDigitSystemFont(ofSize: 11, weight: .regular)
        outputSummaryLabel.textColor = .tertiaryLabelColor
        outputSummaryLabel.lineBreakMode = .byTruncatingMiddle
        outputSummaryLabel.translatesAutoresizingMaskIntoConstraints = false

        let separator = NSBox()
        separator.boxType = .separator
        separator.translatesAutoresizingMaskIntoConstraints = false

        cancelButton.title = L10n.string(.exportCancelButton)
        cancelButton.bezelStyle = .rounded
        cancelButton.keyEquivalent = "\u{1b}"
        cancelButton.target = self
        cancelButton.action = #selector(cancelTapped)

        exportButton.title = L10n.string(.exportActionButton)
        exportButton.bezelStyle = .rounded
        exportButton.keyEquivalent = "\r"
        exportButton.target = self
        exportButton.action = #selector(exportTapped)

        let buttons = NSStackView(views: [cancelButton, exportButton])
        buttons.orientation = .horizontal
        buttons.spacing = 10
        buttons.translatesAutoresizingMaskIntoConstraints = false

        [header, grid, outputSummaryLabel, separator, buttons].forEach { content.addSubview($0) }

        NSLayoutConstraint.activate([
            header.topAnchor.constraint(equalTo: content.topAnchor, constant: 20),
            header.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 24),
            header.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -24),

            grid.topAnchor.constraint(equalTo: header.bottomAnchor, constant: 18),
            grid.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 24),
            grid.trailingAnchor.constraint(lessThanOrEqualTo: content.trailingAnchor, constant: -24),

            qualitySlider.widthAnchor.constraint(equalToConstant: 190),
            qualityValueLabel.widthAnchor.constraint(equalToConstant: 40),
            sizePopup.widthAnchor.constraint(greaterThanOrEqualToConstant: 210),

            outputSummaryLabel.topAnchor.constraint(equalTo: grid.bottomAnchor, constant: 14),
            outputSummaryLabel.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 24),
            outputSummaryLabel.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -24),

            separator.topAnchor.constraint(equalTo: outputSummaryLabel.bottomAnchor, constant: 14),
            separator.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            separator.trailingAnchor.constraint(equalTo: content.trailingAnchor),

            buttons.topAnchor.constraint(equalTo: separator.bottomAnchor, constant: 12),
            buttons.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -24),
            buttons.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -16),
            exportButton.widthAnchor.constraint(greaterThanOrEqualToConstant: 96),
            cancelButton.widthAnchor.constraint(greaterThanOrEqualToConstant: 80),
        ])
    }

    private func configureRowLabel(_ label: NSTextField, text: String) {
        label.stringValue = text
        label.font = .systemFont(ofSize: 13)
        label.alignment = .right
    }

    private func updateDynamicRows() {
        let showQuality = selectedFormat.supportsQuality
        qualitySlider.isHidden = !showQuality
        qualityValueLabel.isHidden = !showQuality
        losslessLabel.isHidden = showQuality

        let showBitDepth = selectedFormat.supportsBitDepthSelection
        grid.row(at: 2).isHidden = !showBitDepth
    }

    private func updateSummary() {
        let target = ImageExporter.targetSize(forWidth: sourceWidth, height: sourceHeight, maxDimension: selectedMaxDimension)
        let baseName = sourceURL.deletingPathExtension().lastPathComponent
        let filename = "\(baseName).\(selectedFormat.fileExtension)"
        let depthKey: L10n.Key = selectedBitDepth == .sixteen ? .exportBitDepth16 : .exportBitDepth8
        let depth = selectedFormat.supportsBitDepthSelection ? "  ·  \(L10n.string(depthKey))" : ""
        let quality = selectedFormat.supportsQuality ? "  ·  Q\(selectedQuality)" : ""
        outputSummaryLabel.stringValue = "\(filename)  ·  \(target.width) × \(target.height) px\(depth)\(quality)"
    }

    @objc private func formatChanged() {
        let idx = formatSegment.selectedSegment
        guard supportedFormats.indices.contains(idx) else { return }
        selectedFormat = supportedFormats[idx]
        updateDynamicRows()
        updateSummary()
    }

    @objc private func qualityChanged() {
        selectedQuality = Int(qualitySlider.doubleValue.rounded())
        qualityValueLabel.stringValue = "\(selectedQuality)%"
        updateSummary()
    }

    @objc private func bitDepthChanged() {
        selectedBitDepth = bitDepthSegment.selectedSegment == 1 ? .sixteen : .eight
        updateSummary()
    }

    @objc private func sizeChanged() {
        let tag = sizePopup.selectedItem?.tag ?? 0
        selectedMaxDimension = tag > 0 ? tag : nil
        updateSummary()
    }

    @objc private func cancelTapped() {
        guard let sheet = window else { return }
        sheet.sheetParent?.endSheet(sheet, returnCode: .cancel)
    }

    @objc private func exportTapped() {
        UserDefaults.standard.set(selectedFormat.rawValue, forKey: DefaultsKeys.lastFormat)
        UserDefaults.standard.set(selectedQuality, forKey: DefaultsKeys.lastQuality)
        UserDefaults.standard.set(selectedBitDepth.rawValue, forKey: DefaultsKeys.lastBitDepth)

        let options = ExportOptions(
            format: selectedFormat,
            quality: selectedQuality,
            tiffBitDepth: selectedBitDepth,
            maxDimension: selectedMaxDimension
        )
        guard let sheet = window else { return }
        sheet.sheetParent?.endSheet(sheet, returnCode: .OK)
        onConfirm(options)
    }
}
