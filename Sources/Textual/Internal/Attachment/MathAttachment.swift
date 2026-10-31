import SwiftUI
import RaTeX

/// Attachment that renders a LaTeX math expression with the RaTeX engine
/// (pure-Rust KaTeX-compatible typesetter: `RaTeXEngine.parse` → `DisplayList`,
/// drawn via `RaTeXRenderer` in ``RaTeXMathView``).
///
/// Sizing contract (mirrors the previous SwiftUIMath implementation):
/// - `sizeThatFits` returns the typeset formula size in points
///   (`DisplayList.width/height/depth` are em units × font size).
/// - `baselineOffset` is the negative depth below the baseline, so the
///   attachment sits on the same baseline as surrounding text.
///
/// The `DisplayList` is shared through ``RaTeXMathCache``: geometry is
/// color-independent (cached by latex + style + fontSize), while the drawable
/// list is cached additionally by the resolved color (RaTeX bakes the default
/// color into the layout at parse time).
struct MathAttachment: Attachment {
  enum DisplayStyle: Sendable {
    case inline
    case block
  }

  var description: String {
    switch displayStyle {
    case .inline:
      return "$\(latex)$"
    case .block:
      return "$$\(latex)$$"
    }
  }

  var selectionStyle: AttachmentSelectionStyle {
    .text
  }

  let latex: String
  let displayStyle: DisplayStyle

  init(latex: String, style: DisplayStyle) {
    self.latex = latex
    self.displayStyle = style
  }

  var body: some View {
    RaTeXMathView(latex: latex, style: displayStyle)
  }

  func baselineOffset(in environment: TextEnvironmentValues) -> CGFloat {
    let fontSize = FontScaled(environment.mathProperties.fontScale).resolve(in: environment)
    let metrics = RaTeXMathCache.shared.metrics(for: latex, style: displayStyle, fontSize: fontSize)
    return -metrics.depth
  }

  func sizeThatFits(_ proposal: ProposedViewSize, in environment: TextEnvironmentValues) -> CGSize {
    let fontSize = FontScaled(environment.mathProperties.fontScale).resolve(in: environment)
    let metrics = RaTeXMathCache.shared.metrics(for: latex, style: displayStyle, fontSize: fontSize)
    return CGSize(width: metrics.width, height: metrics.totalHeight)
  }
}
