import SwiftUI

/// Properties that control how Textual renders math expressions.
///
/// The math engine is RaTeX (pure-Rust KaTeX-compatible typesetter), which
/// always typesets with the bundled KaTeX font set (19 faces) plus a system
/// Unicode fallback for out-of-glyph-set characters (CJK, emoji).
/// ``FontName`` is therefore no longer a live selector: the raw values below
/// are kept as stable identifiers for source compatibility, but the engine
/// does not switch font families based on them. ``fontScale`` and
/// ``textAlignment`` remain fully functional.
public struct MathProperties: Sendable, Hashable {
  public struct FontName: Hashable, Sendable, RawRepresentable, ExpressibleByStringLiteral {
    public let rawValue: String

    public init(rawValue: String) {
      self.rawValue = rawValue
    }

    public init(stringLiteral value: StringLiteralType) {
      self.rawValue = value
    }
  }

  /// The math font family to use.
  ///
  /// Retained for API compatibility; the RaTeX engine renders with the KaTeX
  /// font set regardless of this value.
  public var fontName: FontName

  /// Scales the math font relative to the surrounding text.
  public var fontScale: CGFloat

  /// The alignment applied to block math paragraphs.
  public var textAlignment: TextAlignment

  public init(
    fontName: FontName = .latinModern,
    fontScale: CGFloat = 1.2,
    textAlignment: TextAlignment = .center
  ) {
    self.fontName = fontName
    self.fontScale = fontScale
    self.textAlignment = textAlignment
  }
}

extension MathProperties.FontName {
  /// Historical values carried over from the SwiftUIMath-backed implementation
  /// (kept so existing call sites compile; the RaTeX engine ignores them).
  public static let latinModern: Self = .init(rawValue: "latin-modern")
  public static let kpMathLight: Self = .init(rawValue: "kp-math-light")
  public static let kpMathSans: Self = .init(rawValue: "kp-math-sans")
  public static let xits: Self = .init(rawValue: "xits")
  public static let termes: Self = .init(rawValue: "termes")
  public static let asana: Self = .init(rawValue: "asana-math")
  public static let euler: Self = .init(rawValue: "euler-math")
  public static let fira: Self = .init(rawValue: "fira")
  public static let notoSans: Self = .init(rawValue: "noto-sans-math")
  public static let libertinus: Self = .init(rawValue: "libertinus")
  public static let garamond: Self = .init(rawValue: "garamond-math")
  public static let leteSans: Self = .init(rawValue: "lete-sans-math")
}

extension EnvironmentValues {
  @Entry var mathProperties = MathProperties()
}
