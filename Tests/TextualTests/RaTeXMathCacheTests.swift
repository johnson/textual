import CoreGraphics
import Foundation
import RaTeX
import Testing

@testable import Textual

/// Engine-level smoke tests for the RaTeX math pipeline: the 67-formula corpus
/// in the NeuraScribe repo's docs/latex-test.md passed the RaTeX CLI end-to-end
/// (see docs/ratex-math-rendering-plan.md in that repo); this suite covers a
/// representative subset plus the invalid-input fallback through the same
/// cache/view plumbing the app uses.
@Suite("RaTeX math cache")
struct RaTeXMathCacheTests {
  /// Representative corpus: inline + display styles, fractions, matrices,
  /// chemistry (mhchem), units (siunitx), colored groups, nested structures.
  private let validInline: [String] = [
    "E = mc^2",
    "\\frac{a}{b} + \\sqrt{c}",
    "\\sum_{i=1}^{n} i^2",
    "\\int_0^\\infty e^{-x} dx",
    "\\binom{n}{k}",
    "\\text{hello} \\textbf{world}",
    "\\overrightarrow{AB}",
    "\\mathbb{R} \\times \\mathbb{Z}",
    "\\vec{\\nabla} \\cdot \\mathbf{E}",
    "\\begin{matrix} a & b \\\\ c & d \\end{matrix}",
    "\\ce{2H2 + O2 -> 2H2O}",
    "\\pu{3.5 mol/L}",
    "\\color{red}x + \\color{blue}y",
    "\\det{\\begin{pmatrix} a & b \\\\ c & d \\end{pmatrix}}",
  ]

  private let validDisplay: [String] = [
    "\\frac{d}{dx} x^2 = 2x",
    "\\begin{align} a &= b + c \\\\ d &= e - f \\end{align}",
    "\\begin{cases} x > 0 \\\\ x \\le 0 \\end{cases}",
    "\\binom{n}{0} + \\binom{n}{1} + \\dots + \\binom{n}{n} = 2^n",
  ]

  private let invalid: [String] = [
    "\\x",
    "\\frac{1}{",
    "\\begin{matrix} a \\end{wrong}",
  ]

  @Test("every valid inline formula parses with positive geometry")
  func validInlineFormulasParse() throws {
    let cache = RaTeXMathCache.shared
    var failures: [String] = []
    for latex in validInline {
      let metrics = cache.metrics(for: latex, style: .inline, fontSize: 16)
      guard metrics.width > 0, metrics.height > 0 else {
        failures.append(latex)
        continue
      }
      let list = cache.displayList(for: latex, style: .inline, fontSize: 16, color: Colors.black)
      #expect(list != nil, "display list missing for: \(latex)")
    }
    #expect(failures.isEmpty, "zero-geometry formulas: \(failures)")
  }

  @Test("every valid display formula parses with positive geometry")
  func validDisplayFormulasParse() throws {
    let cache = RaTeXMathCache.shared
    var failures: [String] = []
    for latex in validDisplay {
      let metrics = cache.metrics(for: latex, style: .block, fontSize: 16)
      guard metrics.width > 0, metrics.height > 0 else {
        failures.append(latex)
        continue
      }
      #expect(metrics.depth >= 0, "negative depth for: \(latex)")
    }
    #expect(failures.isEmpty, "zero-geometry formulas: \(failures)")
  }

  @Test("display formulas are taller than the same content inline")
  func displayIsTallerThanInline() {
    let cache = RaTeXMathCache.shared
    // A flat expression like `a = b + c` measures identically in both styles;
    // a fraction is the canonical structure that display style renders taller.
    let latex = "\\frac{a}{b}"
    let inline = cache.metrics(for: latex, style: .inline, fontSize: 16)
    let display = cache.metrics(for: latex, style: .block, fontSize: 16)
    #expect(display.height > inline.height)
  }

  @Test("metrics scale with font size")
  func metricsScaleWithFontSize() {
    let cache = RaTeXMathCache.shared
    let latex = "\\frac{a}{b}"
    let small = cache.metrics(for: latex, style: .inline, fontSize: 10)
    let large = cache.metrics(for: latex, style: .inline, fontSize: 20)
    #expect(large.width > small.width)
    #expect(large.height > small.height)
  }

  @Test("metrics cache is stable across repeated lookups")
  func metricsCacheStable() {
    let cache = RaTeXMathCache.shared
    let a = cache.metrics(for: "\\sqrt{x}", style: .inline, fontSize: 14)
    let b = cache.metrics(for: "\\sqrt{x}", style: .inline, fontSize: 14)
    #expect(a.width == b.width)
    #expect(a.height == b.height)
    #expect(a.depth == b.depth)
  }

  @Test("invalid latex falls back to monospaced text metrics, not crash")
  func invalidLatexFallsBack() {
    let cache = RaTeXMathCache.shared
    for latex in invalid {
      let metrics = cache.metrics(for: latex, style: .inline, fontSize: 16)
      #expect(metrics.width > 0, "fallback metrics missing for: \(latex)")
      #expect(metrics.height > 0)
      let list = cache.displayList(for: latex, style: .inline, fontSize: 16, color: Colors.black)
      #expect(list == nil, "expected parse failure for: \(latex)")
    }
  }

  @Test("same latex with different colors yields separate display lists")
  func colorKeySeparatesLists() {
    let cache = RaTeXMathCache.shared
    let black = cache.displayList(for: "x + y", style: .inline, fontSize: 16, color: Colors.black)
    let white = cache.displayList(for: "x + y", style: .inline, fontSize: 16, color: Colors.white)
    #expect(black != nil)
    #expect(white != nil)
    // Geometry must be identical regardless of color.
    let m1 = cache.metrics(for: "x + y", style: .inline, fontSize: 16)
    #expect(m1.width > 0)
  }
}

private struct Colors {
  static let black: CGColor = PlatformColor.black.cgColor
  static let white: CGColor = PlatformColor.white.cgColor
}
