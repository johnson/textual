import CoreGraphics
import SwiftUI
import RaTeX
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// Renders one math expression with the RaTeX engine.
///
/// Resolves the current environment color, fetches the cached `DisplayList`
/// from ``RaTeXMathCache``, and draws it in a CoreGraphics-backed platform
/// view. When the LaTeX does not parse, the raw source is shown as monospaced
/// text instead of vanishing silently.
struct RaTeXMathView: View {
  @Environment(\.textEnvironment) private var environment
  @Environment(\.self) private var environmentValues

  let latex: String
  let style: MathAttachment.DisplayStyle

  var body: some View {
    let fontSize = FontScaled(environment.mathProperties.fontScale).resolve(in: environment)
    let metrics = RaTeXMathCache.shared.metrics(for: latex, style: style, fontSize: fontSize)
    let list = RaTeXMathCache.shared.displayList(
      for: latex,
      style: style,
      fontSize: fontSize,
      color: resolvedColor()
    )

    if let list {
      RaTeXDrawingView(list: list, fontSize: fontSize)
        .frame(width: metrics.width, height: metrics.totalHeight)
    } else {
      // Unparseable LaTeX: keep the source visible rather than empty space.
      Text(latex)
        .font(.system(size: max(1, fontSize * 0.9), design: .monospaced))
        .minimumScaleFactor(0.5)
        .frame(width: metrics.width, height: metrics.totalHeight, alignment: .leading)
    }
  }

  /// The formula ink color.
  ///
  /// `.primary` resolved in the current environment, so the formula follows
  /// the color scheme (black in light, white in dark) exactly like default
  /// text does. NOTE (macOS 27 SDK): the old
  /// `@Environment(\.foregroundStyle)` idiom no longer compiles — the
  /// `EnvironmentValues.foregroundStyle` property has been removed from the
  /// SDK in this generation (verified against the SwiftUICore module
  /// interfaces), so a custom `.foregroundStyle(...)` applied by a caller is
  /// *not* picked up; formulas render in the default label color. That is the
  /// SwiftUIMath-era default too (it rendered in label color), so no visual
  /// regression for default styling.
  private func resolvedColor() -> CGColor {
    Color.primary.resolve(in: environmentValues).cgColor
  }
}

// MARK: - Platform drawing view

#if os(macOS)

final class RaTeXMathNSView: NSView {
  var renderer: RaTeXRenderer?

  /// Y-down coordinate space: `RaTeXRenderer.draw(in:)` assumes a flipped
  /// (UIKit-style) context, with glyph baselines measured downward from the
  /// top edge of the bounding box.
  override var isFlipped: Bool { true }

  override func draw(_ dirtyRect: NSRect) {
    // `NSGraphicsContext.current` is the drawing context for the duration of
    // `draw(_:)`. (The older `context(for:)` NSView method is not visible to
    // the macOS 27.2 SDK's Swift surface on this toolchain — verified with a
    // bare `swiftc -typecheck` probe — so use the context object instead.)
    guard let renderer, let context = NSGraphicsContext.current?.cgContext else { return }
    renderer.draw(in: context)
  }
}

struct RaTeXDrawingView: NSViewRepresentable {
  let list: DisplayList
  let fontSize: CGFloat

  func makeNSView(context: Context) -> RaTeXMathNSView {
    let view = RaTeXMathNSView()
    view.renderer = RaTeXRenderer(displayList: list, fontSize: fontSize)
    return view
  }

  func updateNSView(_ nsView: RaTeXMathNSView, context: Context) {
    nsView.renderer = RaTeXRenderer(displayList: list, fontSize: fontSize)
    nsView.needsDisplay = true
  }
}

#else

final class RaTeXMathUIView: UIView {
  var renderer: RaTeXRenderer?

  override func draw(_ rect: CGRect) {
    guard let renderer, let context = UIGraphicsGetCurrentContext() else { return }
    renderer.draw(in: context)
  }
}

struct RaTeXDrawingView: UIViewRepresentable {
  let list: DisplayList
  let fontSize: CGFloat

  func makeUIView(context: Context) -> RaTeXMathUIView {
    let view = RaTeXMathUIView()
    view.renderer = RaTeXRenderer(displayList: list, fontSize: fontSize)
    return view
  }

  func updateUIView(_ uiView: RaTeXMathUIView, context: Context) {
    uiView.renderer = RaTeXRenderer(displayList: list, fontSize: fontSize)
    uiView.setNeedsDisplay()
  }
}

#endif
