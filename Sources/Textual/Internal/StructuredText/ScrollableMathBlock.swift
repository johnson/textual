import SwiftUI

// MARK: - Overview
//
// `ScrollableMathBlock` renders display (block) math as a live SwiftUI view
// inside ``Overflow`` — Textual's gesture-aware horizontal-scroll container.
//
// Block math must NOT go through the text-attachment path when it can overflow:
// attachments are drawn as static Canvas symbols that cannot receive touches,
// and a plain `ScrollView` overlaid on top loses the pan gesture to the UIKit
// text-selection overlay (which only excludes regions registered through
// `OverflowFrameKey`). ``Overflow`` registers that exclusion, so the formula
// pans correctly and text selection stays local to the scroll region.
//
// Inline math (`$…$`) still uses the attachment path — it sits inside a text
// line and is short enough that overflow is rare.
struct ScrollableMathBlock: View {
  @Environment(\.mathProperties) private var mathProperties

  let latex: String
  let style: MathAttachment.DisplayStyle

  var body: some View {
    Overflow { state in
      // `minWidth` (never `.infinity`, which is unbounded inside a horizontal
      // ScrollView): a formula narrower than the container is padded out to
      // the container width and aligned (centered by default); a wider formula
      // keeps its natural width from `RaTeXMathView` and pans horizontally.
      RaTeXMathView(latex: latex, style: style)
        .frame(minWidth: state.containerWidth, alignment: alignment)
    }
  }

  private var alignment: Alignment {
    switch mathProperties.textAlignment {
    case .center:
      return .center
    case .trailing:
      return .trailing
    default:
      return .leading
    }
  }
}
