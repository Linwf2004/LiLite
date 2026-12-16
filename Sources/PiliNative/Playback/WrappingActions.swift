import SwiftUI

/// Keep every action reachable when a panel narrows or text grows, without a second scroll axis.
@available(iOS 16, *)
struct WrappingActionsLayout: Layout {
  var spacing: CGFloat = 12
  var rowSpacing: CGFloat = 8
  var trailing = false
  struct Plan {
    let width: CGFloat, height: CGFloat, spacing: CGFloat, rowSpacing: CGFloat
    let frames: [CGRect], rowEnds: [CGFloat]
  }
  struct Cache {
    let ideal: [CGSize], totalIdealWidth: CGFloat
    var plan: Plan?
  }
  func makeCache(subviews: Subviews) -> Cache {
    let ideal = subviews.map { $0.sizeThatFits(.unspecified) }
    return Cache(ideal: ideal, totalIdealWidth: ideal.reduce(0) { $0 + max(0, $1.width.isFinite ? $1.width : 0) })
  }
  private func frames(width proposed: CGFloat?, subviews: Subviews, cache: inout Cache) -> Plan {
    let ideal = cache.ideal
    let natural = cache.totalIdealWidth + spacing * CGFloat(max(0, ideal.count - 1))
    let width = max(1, proposed.flatMap { $0.isFinite ? $0 : nil } ?? natural)
    if let plan = cache.plan, plan.width == width, plan.spacing == spacing, plan.rowSpacing == rowSpacing { return plan }
    var x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0, result: [CGRect] = []
    for (index, view) in subviews.enumerated() {
      let available = min(width, max(1, ideal[index].width.isFinite ? ideal[index].width : width))
      let measured = view.sizeThatFits(.init(width: available, height: nil))
      let size = CGSize(width: min(width, max(0, measured.width)), height: max(0, measured.height))
      if x > 0, x + size.width > width { x = 0; y += row + rowSpacing; row = 0 }
      result.append(.init(origin: .init(x: x, y: y), size: size))
      x += size.width + spacing; row = max(row, size.height)
    }
    var ends = Array(repeating: CGFloat.zero, count: result.count)
    for index in result.indices.reversed() {
      let next = index + 1
      ends[index] = next < result.count && result[next].minY == result[index].minY ? ends[next] : result[index].maxX
    }
    let plan = Plan(width: width, height: y + row, spacing: spacing, rowSpacing: rowSpacing, frames: result, rowEnds: ends)
    cache.plan = plan
    return plan
  }
  func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) -> CGSize {
    let result = frames(width: proposal.width, subviews: subviews, cache: &cache)
    return .init(width: result.width, height: result.height)
  }
  func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) {
    let result = frames(width: bounds.width, subviews: subviews, cache: &cache)
    for (index, view) in subviews.enumerated() {
      let frame = result.frames[index]
      let offset = trailing ? max(0, bounds.width - result.rowEnds[index]) : 0
      view.place(at: .init(x: bounds.minX + frame.minX + offset, y: bounds.minY + frame.minY), anchor: .topLeading, proposal: .init(frame.size))
    }
  }
}

/// Flow layout for action rows. iOS 16+ uses the `Layout` implementation
/// above; iOS 15 measures children with preferences and offsets them into
/// rows (same spacing/rowSpacing/trailing semantics, one extra layout pass).
struct WrappingActions<Content: View>: View {
  var spacing: CGFloat = 12
  var rowSpacing: CGFloat = 8
  var trailing = false
  @ViewBuilder let content: () -> Content
  var body: some View {
    if #available(iOS 16, *) {
      WrappingActionsLayout(spacing: spacing, rowSpacing: rowSpacing, trailing: trailing) {
        content()
      }
    } else {
      WrappingActionsFallback(spacing: spacing, rowSpacing: rowSpacing, trailing: trailing) {
        content()
      }
    }
  }
}

private struct WrappingSizesKey: PreferenceKey {
  static var defaultValue: [Int: CGSize] { [:] }
  static func reduce(value: inout [Int: CGSize], nextValue: () -> [Int: CGSize]) {
    value.merge(nextValue()) { _, new in new }
  }
}
private struct WrappingWidthKey: PreferenceKey {
  static var defaultValue: CGFloat { 0 }
  static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
    value = max(value, nextValue())
  }
}

private struct WrappingActionsFallback<Content: View>: View {
  var spacing: CGFloat
  var rowSpacing: CGFloat
  var trailing: Bool
  @ViewBuilder let content: () -> Content
  @State private var sizes: [Int: CGSize] = [:]
  @State private var width: CGFloat = 0

  private func plan(count: Int) -> (frames: [CGRect], height: CGFloat) {
    let available = max(1, width)
    var frames: [CGRect] = []
    var x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0
    for index in 0..<count {
      let size = sizes[index] ?? .zero
      let w = min(available, max(0, size.width))
      if x > 0, x + w > available { x = 0; y += row + rowSpacing; row = 0 }
      frames.append(CGRect(x: x, y: y, width: w, height: max(0, size.height)))
      x += w + spacing
      row = max(row, size.height)
    }
    if trailing {
      // Shift each row so its last item ends at the trailing edge.
      var start = 0
      while start < frames.count {
        var end = start
        while end + 1 < frames.count, frames[end + 1].minY == frames[start].minY { end += 1 }
        let shift = max(0, available - frames[end].maxX)
        for i in start...end { frames[i].origin.x += shift }
        start = end + 1
      }
    }
    return (frames, y + row)
  }

  var body: some View {
    _VariadicView.Tree(WrappingRoot(spacing: spacing, rowSpacing: rowSpacing, trailing: trailing,
                                    sizes: $sizes, width: $width, plan: plan)) {
      content()
    }
    .frame(maxWidth: .infinity, alignment: .topLeading)
    .background(
      GeometryReader { proxy in
        Color.clear.preference(key: WrappingWidthKey.self, value: proxy.size.width)
      }
    )
    .onPreferenceChange(WrappingWidthKey.self) { if $0 > 0 { width = $0 } }
    .onPreferenceChange(WrappingSizesKey.self) { sizes = $0 }
  }

  private struct WrappingRoot: _VariadicView.MultiViewRoot {
    var spacing: CGFloat
    var rowSpacing: CGFloat
    var trailing: Bool
    @Binding var sizes: [Int: CGSize]
    @Binding var width: CGFloat
    var plan: (Int) -> (frames: [CGRect], height: CGFloat)
    @ViewBuilder
    func body(children: _VariadicView.Children) -> some View {
      let result = plan(children.count)
      ZStack(alignment: .topLeading) {
        ForEach(Array(children.enumerated()), id: \.element.id) { index, child in
          child
            .background(
              GeometryReader { proxy in
                Color.clear.preference(key: WrappingSizesKey.self, value: [index: proxy.size])
              }
            )
            .offset(
              x: index < result.frames.count ? result.frames[index].minX : 0,
              y: index < result.frames.count ? result.frames[index].minY : 0)
        }
      }
      .frame(height: result.height, alignment: .topLeading)
    }
  }
}
