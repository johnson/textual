import CoreGraphics
import Foundation
import RaTeX
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// Typeset metrics of one formula, in points.
struct RaTeXMathMetrics: Hashable, Sendable {
  var width: CGFloat
  /// Ascent above the baseline.
  var height: CGFloat
  /// Descent below the baseline.
  var depth: CGFloat

  var totalHeight: CGFloat {
    height + depth
  }
}

/// Process-wide cache for RaTeX parse results.
///
/// RaTeX bakes the default formula color into the layout at parse time, so the
/// drawable `DisplayList` is cached per (latex, style, fontSize, color).
/// Typeset geometry (width / height / depth) is color-independent and cached
/// per (latex, style, fontSize); `MathAttachment.sizeThatFits` and
/// `baselineOffset` consume that cheaper key.
///
/// All access is serialized by an `NSLock`; the class is `@unchecked Sendable`
/// because `DisplayList` (declared in a Swift-5-mode module) is not
/// `Sendable`.
final class RaTeXMathCache: @unchecked Sendable {
  static let shared = RaTeXMathCache()
  private init() {}

  private let lock = NSLock()
  private var metricsByGeometryKey: [GeometryKey: RaTeXMathMetrics] = [:]
  private var listByListKey: [ListKey: DisplayList] = [:]
  private var failedLatex: Set<String> = []

  struct GeometryKey: Hashable {
    let latex: String
    let style: Int
    let fontSize: Double
  }

  struct ListKey: Hashable {
    let latex: String
    let style: Int
    let fontSize: Double
    /// sRGB color packed as 0xAARRGGBB.
    let color: Int64
  }

  private static let maxEntries = 2048

  // MARK: - Public API

  /// Typeset geometry in points. Falls back to the raw-Latex text size when
  /// the source does not parse (mirrors the view's fallback rendering).
  func metrics(for latex: String, style: MathAttachment.DisplayStyle, fontSize: CGFloat) -> RaTeXMathMetrics {
    let geometryKey = GeometryKey(latex: latex, style: Self.styleCode(style), fontSize: fontSize)
    lock.lock()
    let cached = metricsByGeometryKey[geometryKey]
    let failed = failedLatex.contains(latex)
    lock.unlock()

    if let cached {
      return cached
    }
    if failed {
      return Self.textFallbackMetrics(latex: latex, fontSize: fontSize)
    }

    switch try? RaTeXEngine.shared.parse(latex, displayMode: style == .block, color: Self.platformColor(from: Self.neutralColor)) {
    case .some(let list):
      let metrics = Self.metrics(from: list, fontSize: fontSize)
      lock.lock()
      self.trimIfNeededLocked()
      metricsByGeometryKey[geometryKey] = metrics
      listByListKey[ListKey(latex: latex, style: Self.styleCode(style), fontSize: fontSize, color: Self.colorKey(Self.neutralColor))] = list
      lock.unlock()
      return metrics
    case nil:
      lock.lock()
      failedLatex.insert(latex)
      lock.unlock()
      return Self.textFallbackMetrics(latex: latex, fontSize: fontSize)
    }
  }

  /// The drawable display list for the resolved color, or `nil` when the
  /// source does not parse (the view then renders the raw LaTeX text).
  func displayList(for latex: String, style: MathAttachment.DisplayStyle, fontSize: CGFloat, color: CGColor) -> DisplayList? {
    let listKey = ListKey(latex: latex, style: Self.styleCode(style), fontSize: fontSize, color: Self.colorKey(color))
    lock.lock()
    let cached = listByListKey[listKey]
    let failed = failedLatex.contains(latex)
    lock.unlock()

    if let cached {
      return cached
    }
    if failed {
      return nil
    }

    guard let list = try? RaTeXEngine.shared.parse(
      latex,
      displayMode: style == .block,
      color: Self.platformColor(from: color)
    ) else {
      lock.lock()
      failedLatex.insert(latex)
      lock.unlock()
      return nil
    }

    lock.lock()
    self.trimIfNeededLocked()
    let geometryKey = GeometryKey(latex: latex, style: Self.styleCode(style), fontSize: fontSize)
    if metricsByGeometryKey[geometryKey] == nil {
      metricsByGeometryKey[geometryKey] = Self.metrics(from: list, fontSize: fontSize)
    }
    listByListKey[listKey] = list
    lock.unlock()
    return list
  }

  // MARK: - Helpers

  static func styleCode(_ style: MathAttachment.DisplayStyle) -> Int {
    style == .block ? 1 : 0
  }

  private static func metrics(from list: DisplayList, fontSize: CGFloat) -> RaTeXMathMetrics {
    .init(
      width: CGFloat(list.width) * fontSize,
      height: CGFloat(list.height) * fontSize,
      depth: CGFloat(list.depth) * fontSize
    )
  }

  /// Size of the monospaced raw-Latex fallback text (matches
  /// ``RaTeXMathView``'s fallback font).
  private static func textFallbackMetrics(latex: String, fontSize: CGFloat) -> RaTeXMathMetrics {
    let size = max(1, fontSize * 0.9)
    #if os(macOS)
    let font = NSFont.monospacedSystemFont(ofSize: size, weight: .regular)
    let measured = NSAttributedString(string: latex, attributes: [.font: font]).size()
    #else
    let font = UIFont.monospacedSystemFont(ofSize: size, weight: .regular)
    let measured = (latex as NSString).size(withAttributes: [.font: font])
    #endif
    return .init(width: measured.width, height: measured.height, depth: measured.height * 0.3)
  }

  /// Pack a `CGColor` as 0xAARRGGBB (converted to sRGB first) for a stable
  /// cache key.
  private static func colorKey(_ color: CGColor) -> Int64 {
    guard let converted = color.converted(to: CGColorSpace(name: CGColorSpace.sRGB)!, intent: .defaultIntent, options: nil)
    else {
      return 0
    }
    guard let components = converted.components, components.count >= 4 else {
      // Gray space: single component, opaque.
      let gray = UInt64((CGFloat(converted.components?[0] ?? 0) * 255).rounded())
      return Int64(gray << 16 | gray << 8 | gray) | 0xFF
    }
    let bytes: [UInt64] = components.prefix(4).map { UInt64((CGFloat($0) * 255).rounded()) }
    return Int64(bytes[3] << 24 | bytes[2] << 16 | bytes[1] << 8 | bytes[0])
  }

  /// The color used for parses that only need geometry. Typeset geometry is
  /// color-independent, so neutral black keeps the resulting list reusable for
  /// drawing (it lands in the list cache under the matching color key).
  private static let neutralColor: CGColor = CGColor(gray: 0, alpha: 1)

  /// The engine takes a platform color; the cache keys lists by CGColor, so
  /// convert at the boundary. The failable initializers fall back to black —
  /// a converted standard UI color is the expected case, and the rendered
  /// color is only an approximation of the requested CGColor in edge cases
  /// (e.g. pattern colors), which math views never use.
  private static func platformColor(from color: CGColor) -> PlatformColor {
    #if os(macOS)
    NSColor(cgColor: color) ?? .black
    #else
    UIColor(cgColor: color) ?? .black
    #endif
  }

  private func trimIfNeededLocked() {
    if metricsByGeometryKey.count > Self.maxEntries {
      metricsByGeometryKey.removeAll()
      listByListKey.removeAll()
      failedLatex.removeAll()
    }
  }
}

// NOTE: `PlatformColor` (NSColor / UIColor) is the public typealias provided
// by the RaTeX module — no local alias is needed (a local one would be
// shadowed/ambiguous against it).
