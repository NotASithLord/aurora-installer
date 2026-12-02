import AppKit
import AuroraInstallerUXCore
import SwiftUI

/// The Space screen's one card: what macOS keeps and what the new system
/// gets in two big numbers, the Light, Balanced and Half presets between
/// them on the numbers' centre line (mockup Space), an exact-size edit pencil,
/// and the disk as a compact two-part bar whose boundary is the handle. Drag
/// the boundary, click a preset, type an exact size, or focus the bar and
/// press the arrow keys. The size is checked (`onSizeChosen`) when a drag ends.
struct SpaceSplitCard: View {
  let plan: PlanDisplay
  let targetName: String
  let isBusy: Bool
  var pendingAllocationBytes: UInt64? = nil
  let onSizeChosen: (UInt64) -> Void
  var onEditingChange: (Bool) -> Void = { _ in }
  var opensSizePromptForPreview = false

  @Environment(\.installerFlavour) private var flavour
  /// The size under the finger, before it is checked.
  @State private var draggedBytes: UInt64?
  @State private var sizeInput = DiskSizeInput()
  @State private var showsSizePrompt = false

  private static let gigabyte: Double = 1_000_000_000

  private var shownBytes: UInt64 { draggedBytes ?? pendingAllocationBytes ?? plan.auroraBytes }
  private var macOSBytes: UInt64 { plan.macOSBytes(for: shownBytes) }

  var body: some View {
    InstallerCard {
      VStack(alignment: .leading, spacing: Space.l) {
        HStack(alignment: .spaceFigureLine, spacing: Space.l) {
          figure("macOS keeps", bytes: macOSBytes, accent: false, alignment: .leading)
          Spacer(minLength: Space.m)
          if plan.isResizable {
            presets
              .alignmentGuide(.spaceFigureLine) { $0[VerticalAlignment.center] }
            Spacer(minLength: Space.m)
          }
          figure("\(targetName) gets", bytes: shownBytes, accent: true, alignment: .trailing)
        }
        SpaceSplitBar(
          macOSBytes: macOSBytes, macOSUsedBytes: macOSUsedBytes, newBytes: shownBytes,
          targetName: targetName,
          onDrag: { fraction in drag(to: fraction) },
          onDragEnd: { commit() },
          onStep: { direction in step(direction) }
        )
        .disabled(isBusy || !plan.isResizable)
        if !plan.isResizable {
          Text("Uses all free space · macOS keeps its size.")
            .font(InstallerTheme.caption)
            .foregroundStyle(flavour.palette.secondaryText.color)
        }
        ForEach(plan.spaceCautions(for: shownBytes), id: \.self) { caution in
          CautionCallout(text: caution)
        }
      }
    }
    .sheet(
      isPresented: $showsSizePrompt,
      onDismiss: {
        if sizeInput.isEditing { cancelSizeEdit() }
      }
    ) {
      DiskSizePrompt(
        input: $sizeInput, minimumBytes: plan.minimumBytes, maximumBytes: plan.maximumBytes,
        onApply: applySizeEdit, onCancel: cancelSizeEdit)
    }
    .onChange(of: plan.auroraBytes) { _, _ in draggedBytes = nil }
    .onAppear {
      #if DEBUG
        if opensSizePromptForPreview { beginSizeEdit() }
      #endif
    }
  }

  /// What macOS already holds: the part of its share the bar draws darker.
  private var macOSUsedBytes: UInt64 {
    guard let free = plan.macOSFreeBeforeAllocationBytes else { return 0 }
    return plan.baselineMacOSBytes > free ? plan.baselineMacOSBytes - free : 0
  }

  private func figure(
    _ title: String, bytes: UInt64, accent: Bool, alignment: HorizontalAlignment
  ) -> some View {
    VStack(alignment: alignment, spacing: Space.xxs) {
      SectionLabel(text: title)
      HStack(alignment: .center, spacing: Space.xs) {
        if accent && plan.isResizable {
          Button(action: beginSizeEdit) {
            Image(systemName: "pencil")
              .font(Font.body.weight(.medium))
              .frame(width: 24, height: 24)
          }
          .buttonStyle(.plain)
          .foregroundStyle(flavour.palette.secondaryText.color)
          .disabled(isBusy)
          .accessibilityLabel("Enter exact size for \(targetName)")
          .help("Enter exact size")
        }
        Text(PlainLanguage.bytes(bytes))
          .font(.system(.largeTitle, design: .rounded).weight(.bold))
          .monospacedDigit()
          .contentTransition(.numericText())
          .foregroundStyle(accent ? flavour.palette.accent.color : flavour.palette.text.color)
          .lineLimit(1)
          .minimumScaleFactor(0.6)
      }
      .alignmentGuide(.spaceFigureLine) { $0[VerticalAlignment.center] }
    }
    .accessibilityElement(children: .combine)
  }

  private func beginSizeEdit() {
    guard plan.isResizable, !isBusy else { return }
    sizeInput.begin(
      bytes: shownBytes, minimum: plan.minimumBytes, maximum: plan.maximumBytes)
    onEditingChange(true)
    showsSizePrompt = true
  }

  private func applySizeEdit() {
    guard let chosen = sizeInput.apply() else { return }
    showsSizePrompt = false
    onEditingChange(false)
    choose(chosen)
  }

  private func cancelSizeEdit() {
    sizeInput.cancel()
    showsSizePrompt = false
    onEditingChange(false)
  }

  // MARK: Presets

  enum Preset: String, CaseIterable, Identifiable {
    case light = "Light"
    case balanced = "Balanced"
    case half = "Half"
    var id: String { rawValue }
  }

  private var presets: some View {
    HStack(spacing: Space.xs) {
      ForEach(Preset.allCases) { preset in
        PresetChip(title: preset.rawValue, selected: bytes(for: preset) == shownBytes) {
          choose(bytes(for: preset))
        }
      }
    }
    .disabled(isBusy || !plan.isResizable)
  }

  /// Light: the least the system needs. Balanced: the installer's own
  /// recommendation, else a third of the disk. Half: half of the disk.
  func bytes(for preset: Preset) -> UInt64 {
    let total = Double(plan.diskTotalBytes)
    let wanted: Double =
      switch preset {
      case .light: Double(plan.minimumBytes)
      case .balanced: plan.recommendedAuroraBytes.map(Double.init) ?? total / 3
      case .half: total / 2
      }
    return clamp(wanted)
  }

  private func clamp(_ bytes: Double) -> UInt64 {
    let rounded = (bytes / Self.gigabyte).rounded() * Self.gigabyte
    return min(plan.maximumBytes, max(plan.minimumBytes, UInt64(max(0, rounded))))
  }

  // MARK: Changes

  private func drag(to fraction: Double) {
    onEditingChange(true)
    let movable = Double(macOSBytes + shownBytes)
    draggedBytes = clamp(movable * (1 - min(1, max(0, fraction))))
  }

  private func commit() {
    onEditingChange(false)
    guard let chosen = draggedBytes else { return }
    choose(chosen)
  }

  private func step(_ direction: Int) {
    // Five gigabytes per press. The boundary moves with the arrow, so right
    // gives macOS more and the new system less.
    let current = Double(shownBytes)
    let next = clamp(current - Double(direction) * Self.gigabyte * 5)
    choose(next)
  }

  private func choose(_ bytes: UInt64) {
    draggedBytes = nil
    if bytes != plan.auroraBytes || pendingAllocationBytes != nil { onSizeChosen(bytes) }
  }
}

/// The disk as two parts: macOS (the space it uses drawn darker) and the new
/// system (the brand gradient under a slowly moving hatch). The boundary is
/// the handle: a notch with grip dots, the resize cursor and a glow on
/// hover, the arrow keys when focused.
struct SpaceSplitBar: View {
  let macOSBytes: UInt64
  let macOSUsedBytes: UInt64
  let newBytes: UInt64
  let targetName: String
  /// The boundary's position, 0 at the left edge and 1 at the right.
  let onDrag: (Double) -> Void
  let onDragEnd: () -> Void
  /// -1 for left, 1 for right.
  let onStep: (Int) -> Void

  @Environment(\.installerFlavour) private var flavour
  @Environment(\.isEnabled) private var isEnabled
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var hovered = false
  @FocusState private var focused: Bool

  /// Compact split-bar height matching the signed-off Space mockup.
  static let height: CGFloat = 56
  private static let handleWidth: CGFloat = 14

  private var total: Double { Double(max(1, macOSBytes + newBytes)) }
  private var macOSFraction: Double { Double(macOSBytes) / total }

  var body: some View {
    GeometryReader { proxy in
      let width = proxy.size.width
      let split = max(0, min(width, width * macOSFraction))
      ZStack(alignment: .leading) {
        macOSPart(width: split)
        newPart
          .frame(width: max(0, width - split))
          .offset(x: split)
        handle
          .offset(x: split - Self.handleWidth / 2)
          .gesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .named("space-bar"))
              .onChanged { value in onDrag(Double(value.location.x / max(1, width))) }
              .onEnded { _ in onDragEnd() }
          )
      }
    }
    .coordinateSpace(.named("space-bar"))
    .frame(height: Self.height)
    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    .focusable()
    .focused($focused)
    .focusEffectDisabled()
    .overlay(
      RoundedRectangle(cornerRadius: 12, style: .continuous)
        .strokeBorder(Color(nsColor: .keyboardFocusIndicatorColor), lineWidth: 3)
        .padding(-3)
        .opacity(focused ? 1 : 0)
    )
    .onMoveCommand { direction in
      switch direction {
      case .left: onStep(-1)
      case .right: onStep(1)
      default: break
      }
    }
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("Space for \(targetName)")
    .accessibilityValue(PlainLanguage.bytes(newBytes))
    .accessibilityAdjustableAction { direction in
      switch direction {
      case .increment: onStep(-1)
      case .decrement: onStep(1)
      @unknown default: break
      }
    }
  }

  private func macOSPart(width: CGFloat) -> some View {
    let used = Double(macOSUsedBytes) / max(1, Double(macOSBytes))
    return ZStack(alignment: .leading) {
      Rectangle().fill(flavour.palette.macOSSegment.color)
      Rectangle().fill(flavour.palette.macOSUsed.color)
        .frame(width: width * min(1, max(0, used)))
      Text("macOS")
        .font(Font.callout.weight(.semibold))
        .foregroundStyle(flavour.palette.text.color)
        .lineLimit(1)
        .padding(.leading, Space.m)
        .opacity(width > 90 ? 1 : 0)
    }
    .frame(width: width)
  }

  private var newPart: some View {
    ZStack(alignment: .trailing) {
      LinearGradient(
        colors: flavour.palette.gradientColors, startPoint: .leading, endPoint: .trailing)
      MovingHatch(animated: !reduceMotion)
      Text(targetName)
        .font(Font.callout.weight(.semibold))
        .foregroundStyle(Color.black.opacity(0.8))
        .lineLimit(1)
        .padding(.trailing, Space.l)
    }
  }

  private var handle: some View {
    ZStack {
      Rectangle()
        .fill(flavour.palette.background.color)
        .frame(width: Self.handleWidth)
        .shadow(
          color: flavour.palette.accent.color.opacity(hovered || focused ? 0.8 : 0),
          radius: 8)
      VStack(spacing: 3) {
        ForEach(0..<3, id: \.self) { _ in
          Circle().fill(flavour.palette.secondaryText.color).frame(width: 3, height: 3)
        }
      }
    }
    .frame(width: Self.handleWidth)
    .frame(maxHeight: .infinity)
    .contentShape(Rectangle().inset(by: -6))
    .onHover { inside in
      hovered = inside && isEnabled
      if hovered { NSCursor.resizeLeftRight.push() } else { NSCursor.pop() }
    }
    .animation(.easeOut(duration: InstallerMotion.fast), value: hovered)
  }
}

/// Diagonal stripes that drift slowly to show the space is new. Still with
/// Reduce Motion.
struct MovingHatch: View {
  var animated: Bool

  var body: some View {
    TimelineView(.animation(minimumInterval: 1 / 30, paused: !animated)) { context in
      let phase =
        animated
        ? context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 2) / 2
        : 0
      Canvas { graphics, size in
        let spacing: CGFloat = 14
        let shift = CGFloat(phase) * spacing
        var path = Path()
        var x = -size.height + shift
        while x < size.width + size.height {
          path.move(to: CGPoint(x: x, y: size.height))
          path.addLine(to: CGPoint(x: x + size.height, y: 0))
          x += spacing
        }
        graphics.stroke(path, with: .color(.white.opacity(0.22)), lineWidth: 3)
      }
    }
    .allowsHitTesting(false)
    .accessibilityHidden(true)
  }
}

extension VerticalAlignment {
  /// The Space card's number row: the big numbers' centres and the preset
  /// chips' centre share one line.
  fileprivate enum SpaceFigureLine: AlignmentID {
    static func defaultValue(in context: ViewDimensions) -> CGFloat {
      context[VerticalAlignment.center]
    }
  }
  fileprivate static var spaceFigureLine: VerticalAlignment {
    VerticalAlignment(SpaceFigureLine.self)
  }
}
