import SwiftUI

extension StructuredText {
  struct MathCodeBlock: View {
    @Environment(\.paragraphStyle) private var paragraphStyle
    @Environment(\.mathProperties) private var mathProperties

    private let indentationLevel: Int

    init(_ content: AttributedSubstring) {
      let latex = String(content.characters[...])
        .trimmingCharacters(in: .whitespacesAndNewlines)
      self.latex = latex
      self.indentationLevel = content.presentationIntent?.indentationLevel ?? 0
    }

    var body: some View {
      let configuration = BlockStyleConfiguration(
        label: .init(label),
        indentationLevel: indentationLevel
      )
      let resolvedStyle = paragraphStyle.resolve(configuration: configuration)

      AnyView(resolvedStyle)
        .layoutValue(key: BlockAlignmentKey.self, value: mathProperties.textAlignment)
    }

    private var label: some View {
      // ```math fenced blocks: render the formula as a live, horizontally
      // scrollable view so wide formulas can be panned on narrow screens.
      ScrollableMathBlock(latex: latex, style: .block)
    }

    private let latex: String
  }
}
