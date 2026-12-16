import PhotosUI
import SwiftUI
import UIKit
import UniformTypeIdentifiers

// iOS 15 backports for SwiftUI views that only exist on iOS 16/17. Each type
// shadows the SwiftUI/PhotosUI type of the same name inside this module, uses
// the real system view where it exists, and falls back on iOS 15. See
// docs/ios15.md for the degradation list.

// MARK: - ContentUnavailableView (iOS 17)

struct PiliUnavailableTitle: View {
  let title: String
  let systemImage: String
  var body: some View {
    VStack(spacing: 12) {
      Image(systemName: systemImage)
        .font(.system(size: 44, weight: .light))
        .foregroundStyle(.secondary)
      Text(title).font(.title3.weight(.semibold))
    }
  }
}

struct ContentUnavailableView<Label: View, Description: View, Actions: View>: View {
  private let label: Label
  private let description: Description
  private let actions: Actions

  init(
    @ViewBuilder label: () -> Label,
    @ViewBuilder description: () -> Description,
    @ViewBuilder actions: () -> Actions
  ) {
    self.label = label()
    self.description = description()
    self.actions = actions()
  }

  var body: some View {
    if #available(iOS 17, *) {
      SwiftUI.ContentUnavailableView {
        label
      } description: {
        description
      } actions: {
        actions
      }
    } else {
      VStack(spacing: 12) {
        label
        description
          .font(.subheadline)
          .foregroundStyle(.secondary)
          .multilineTextAlignment(.center)
        actions
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .padding(24)
    }
  }
}

extension ContentUnavailableView where Description == EmptyView, Actions == EmptyView {
  init(@ViewBuilder label: () -> Label) {
    self.init(label: label, description: { EmptyView() }, actions: { EmptyView() })
  }
}

extension ContentUnavailableView where Actions == EmptyView {
  init(
    @ViewBuilder label: () -> Label,
    @ViewBuilder description: () -> Description
  ) {
    self.init(label: label, description: description, actions: { EmptyView() })
  }
}

extension ContentUnavailableView where Description == EmptyView {
  init(
    @ViewBuilder label: () -> Label,
    @ViewBuilder actions: () -> Actions
  ) {
    self.init(label: label, description: { EmptyView() }, actions: actions)
  }
}

extension ContentUnavailableView where Label == PiliUnavailableTitle, Description == EmptyView,
  Actions == EmptyView
{
  init(_ title: String, systemImage: String) {
    self.init(label: { PiliUnavailableTitle(title: title, systemImage: systemImage) })
  }
}

extension ContentUnavailableView where Label == PiliUnavailableTitle, Description == Text,
  Actions == EmptyView
{
  init(_ title: String, systemImage: String, description: Text) {
    self.init(
      label: { PiliUnavailableTitle(title: title, systemImage: systemImage) },
      description: { description })
  }

  static func search(text: String) -> Self {
    ContentUnavailableView(
      "无结果", systemImage: "magnifyingglass",
      description: Text("没有与“\(text)”匹配的内容。"))
  }
}

// MARK: - LabeledContent (iOS 16)

struct LabeledContent<Label: View, Content: View>: View {
  private let label: Label
  private let content: Content

  init(@ViewBuilder content: () -> Content, @ViewBuilder label: () -> Label) {
    self.content = content()
    self.label = label()
  }

  var body: some View {
    if #available(iOS 16, *) {
      SwiftUI.LabeledContent {
        content
      } label: {
        label
      }
    } else {
      HStack(alignment: .firstTextBaseline) {
        label
        Spacer(minLength: 12)
        content.foregroundStyle(.secondary)
      }
    }
  }
}

extension LabeledContent where Label == Text {
  init(_ title: String, @ViewBuilder content: () -> Content) {
    self.init(content: content, label: { Text(title) })
  }
}

extension LabeledContent where Label == Text, Content == Text {
  init(_ title: String, value: String) {
    self.init(content: { Text(value) }, label: { Text(title) })
  }
}

// MARK: - ShareLink (iOS 16)
//
// Uniform custom implementation on every OS: a button that presents the system
// share sheet (UIActivityViewController) from the topmost view controller.
// Presenting through UIKit (instead of a SwiftUI sheet) also works when the
// link sits inside a Menu. The shared item/subject/message match ShareLink's.

struct ShareLink<Item, Label: View>: View {
  private let item: Item
  private let subject: Text?
  private let message: Text?
  private let label: Label

  init(
    item: Item, subject: Text? = nil, message: Text? = nil,
    @ViewBuilder label: () -> Label
  ) {
    self.item = item
    self.subject = subject
    self.message = message
    self.label = label()
  }

  var body: some View {
    Button {
      PiliShareSheet.present(item: item, subject: subject, message: message)
    } label: {
      label
    }
  }
}

extension ShareLink where Label == SwiftUI.Label<Text, Image> {
  init(item: Item, subject: Text? = nil, message: Text? = nil) {
    self.init(item: item, subject: subject, message: message) {
      SwiftUI.Label("分享", systemImage: "square.and.arrow.up")
    }
  }

  init(_ title: String, item: Item, subject: Text? = nil, message: Text? = nil) {
    self.init(item: item, subject: subject, message: message) {
      SwiftUI.Label(title, systemImage: "square.and.arrow.up")
    }
  }
}

enum PiliShareSheet {
  @MainActor
  static func present(item: Any, subject: Text?, message: Text?) {
    var items: [Any] = []
    if let message {
      items.append(PiliTextExtraction.plain(message))
    }
    items.append(item)
    let controller = UIActivityViewController(activityItems: items, applicationActivities: nil)
    if let subject {
      controller.setValue(PiliTextExtraction.plain(subject), forKey: "subject")
    }
    // Delay a beat so a presenting Menu finishes dismissing first.
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
      guard let top = topViewController() else { return }
      if let popover = controller.popoverPresentationController {
        popover.sourceView = top.view
        popover.sourceRect = CGRect(
          x: top.view.bounds.midX, y: top.view.bounds.midY, width: 1, height: 1)
      }
      top.present(controller, animated: true)
    }
  }

  @MainActor
  static func topViewController() -> UIViewController? {
    let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    let scene = scenes.first { $0.activationState == .foregroundActive } ?? scenes.first
    var top = (scene?.windows.first { $0.isKeyWindow } ?? scene?.windows.first)?.rootViewController
    while let presented = top?.presentedViewController {
      top = presented
    }
    return top
  }
}

// MARK: - PhotosPicker / PhotosPickerItem (iOS 16)
//
// Backed by PHPickerViewController (iOS 14+) on every OS. The picked image
// bytes are loaded eagerly into the item, so `loadTransferable(type: Data.self)`
// returns them without touching the photo library again.

struct PhotosPickerItem: Equatable, Hashable, Sendable {
  let id: UUID
  let data: Data?

  init(data: Data?) {
    self.id = UUID()
    self.data = data
  }

  static func == (lhs: PhotosPickerItem, rhs: PhotosPickerItem) -> Bool { lhs.id == rhs.id }
  func hash(into hasher: inout Hasher) { hasher.combine(id) }

  func loadTransferable(type: Data.Type) async throws -> Data? { data }
}

enum PiliPhotosPickerFilter {
  case images
}

enum PiliPhotosPickerSelectionBehavior {
  case ordered
  case `default`
}

struct PhotosPicker<Label: View>: View {
  private let maxSelectionCount: Int
  private let label: Label
  private let onPick: ([PhotosPickerItem]) -> Void

  init(
    selection: Binding<PhotosPickerItem?>,
    matching: PiliPhotosPickerFilter,
    @ViewBuilder label: () -> Label
  ) {
    self.maxSelectionCount = 1
    self.label = label()
    self.onPick = { items in selection.wrappedValue = items.first }
  }

  init(
    selection: Binding<[PhotosPickerItem]>,
    maxSelectionCount: Int? = nil,
    selectionBehavior: PiliPhotosPickerSelectionBehavior = .default,
    matching: PiliPhotosPickerFilter,
    @ViewBuilder label: () -> Label
  ) {
    self.maxSelectionCount = maxSelectionCount ?? 0
    self.label = label()
    self.onPick = { items in selection.wrappedValue = items }
  }

  var body: some View {
    Button {
      PiliPhotoPickerPresenter.present(maxSelectionCount: maxSelectionCount, onPick: onPick)
    } label: {
      label
    }
  }
}

extension View {
  /// `photosPicker(isPresented:selection:...)` (iOS 16) via PHPicker.
  func piliPhotosPicker(
    isPresented: Binding<Bool>,
    selection: Binding<[PhotosPickerItem]>,
    maxSelectionCount: Int? = nil,
    selectionBehavior: PiliPhotosPickerSelectionBehavior = .default,
    matching: PiliPhotosPickerFilter
  ) -> some View {
    modifier(
      PiliPhotosPickerModifier(
        isPresented: isPresented, selection: selection,
        maxSelectionCount: maxSelectionCount ?? 0))
  }
}

private struct PiliPhotosPickerModifier: ViewModifier {
  @Binding var isPresented: Bool
  @Binding var selection: [PhotosPickerItem]
  let maxSelectionCount: Int

  func body(content: Content) -> some View {
    content.onChange(of: isPresented) { presented in
      guard presented else { return }
      isPresented = false
      PiliPhotoPickerPresenter.present(maxSelectionCount: maxSelectionCount) { items in
        selection = items
      }
    }
  }
}

enum PiliPhotoPickerPresenter {
  @MainActor
  static func present(maxSelectionCount: Int, onPick: @escaping ([PhotosPickerItem]) -> Void) {
    var configuration = PHPickerConfiguration(photoLibrary: .shared())
    configuration.filter = .images
    configuration.selectionLimit = maxSelectionCount
    if #available(iOS 15, *) {
      configuration.selection = .ordered
    }
    let picker = PHPickerViewController(configuration: configuration)
    let coordinator = Coordinator(onPick: onPick)
    picker.delegate = coordinator
    // Keep the coordinator alive until the picker is dismissed.
    objc_setAssociatedObject(
      picker, &Coordinator.associatedKey, coordinator, .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
      PiliShareSheet.topViewController()?.present(picker, animated: true)
    }
  }

  final class Coordinator: NSObject, PHPickerViewControllerDelegate {
    static var associatedKey: UInt8 = 0
    let onPick: ([PhotosPickerItem]) -> Void

    init(onPick: @escaping ([PhotosPickerItem]) -> Void) {
      self.onPick = onPick
    }

    func picker(
      _ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]
    ) {
      picker.dismiss(animated: true)
      guard !results.isEmpty else { return }
      let providers = results.map(\.itemProvider)
      Task {
        var items: [PhotosPickerItem] = []
        for provider in providers {
          let data = await Self.loadData(from: provider)
          items.append(PhotosPickerItem(data: data))
        }
        let picked = items
        await MainActor.run { onPick(picked) }
      }
    }

    private static func loadData(from provider: NSItemProvider) async -> Data? {
      await withCheckedContinuation { continuation in
        provider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, _ in
          continuation.resume(returning: data)
        }
      }
    }
  }
}

// MARK: - ViewThatFits (iOS 16)
//
// On iOS 15 the last (most compact) alternative is shown. Call sites order
// alternatives from roomiest to tightest, so this keeps every action reachable
// at the cost of the roomier layout. See docs/ios15.md.

struct PiliAxisSet: OptionSet {
  let rawValue: Int
  static let horizontal = PiliAxisSet(rawValue: 1 << 0)
  static let vertical = PiliAxisSet(rawValue: 1 << 1)
}

struct ViewThatFits<Content: View>: View {
  private let axes: PiliAxisSet
  private let content: Content

  init(in axes: PiliAxisSet = [.horizontal, .vertical], @ViewBuilder content: () -> Content) {
    self.axes = axes
    self.content = content()
  }

  var body: some View {
    if #available(iOS 16, *) {
      SwiftUI.ViewThatFits(in: axes.contains(.horizontal) && axes.contains(.vertical)
        ? [.horizontal, .vertical]
        : axes.contains(.vertical) ? .vertical : .horizontal
      ) {
        content
      }
    } else {
      _VariadicView.Tree(LastChildRoot()) { content }
    }
  }

  private struct LastChildRoot: _VariadicView.MultiViewRoot {
    @ViewBuilder func body(children: _VariadicView.Children) -> some View {
      children.last
    }
  }
}

// MARK: - ImageRenderer (iOS 16)

@MainActor
final class ImageRenderer<Content: View> {
  private let content: Content
  var scale: CGFloat = 1
  var isOpaque: Bool = true

  init(content: Content) {
    self.content = content
  }

  var uiImage: UIImage? {
    if #available(iOS 16, *) {
      let renderer = SwiftUI.ImageRenderer(content: content)
      renderer.scale = scale
      renderer.isOpaque = isOpaque
      return renderer.uiImage
    }
    let host = UIHostingController(rootView: content)
    host.view.backgroundColor = .clear
    let size = host.sizeThatFits(in: CGSize(width: 4096, height: 4096))
    guard size.width > 0, size.height > 0 else { return nil }
    host.view.bounds = CGRect(origin: .zero, size: size)
    host.view.layoutIfNeeded()
    let format = UIGraphicsImageRendererFormat()
    format.scale = scale
    format.opaque = isOpaque
    return UIGraphicsImageRenderer(size: size, format: format).image { context in
      host.view.layer.render(in: context.cgContext)
    }
  }
}

/// Best-effort plain string behind a `Text` built from a string literal or a
/// `String` variable (the only shapes ShareLink subject/message use here).
enum PiliTextExtraction {
  static func plain(_ text: Text) -> String {
    var found: [String] = []
    collect(Mirror(reflecting: text), into: &found, depth: 0)
    return found.first ?? ""
  }

  private static func collect(_ mirror: Mirror, into found: inout [String], depth: Int) {
    guard depth < 6, found.isEmpty else { return }
    for child in mirror.children {
      if let value = child.value as? String, !value.isEmpty {
        found.append(value)
        return
      }
      collect(Mirror(reflecting: child.value), into: &found, depth: depth + 1)
      if !found.isEmpty { return }
    }
  }
}

/// Shadow for SwiftUI's iOS 16 `UnevenRoundedRectangle`.
struct UnevenRoundedRectangle: Shape {
  var topLeadingRadius: CGFloat = 0
  var bottomLeadingRadius: CGFloat = 0
  var bottomTrailingRadius: CGFloat = 0
  var topTrailingRadius: CGFloat = 0
  var style: RoundedCornerStyle = .circular
  func path(in rect: CGRect) -> Path {
    if #available(iOS 16, *) {
      return SwiftUI.UnevenRoundedRectangle(
        topLeadingRadius: topLeadingRadius, bottomLeadingRadius: bottomLeadingRadius,
        bottomTrailingRadius: bottomTrailingRadius, topTrailingRadius: topTrailingRadius,
        style: style
      ).path(in: rect)
    }
    func radius(_ value: CGFloat) -> CGFloat {
      min(max(0, value), min(rect.width, rect.height) / 2)
    }
    let tl = radius(topLeadingRadius), bl = radius(bottomLeadingRadius)
    let br = radius(bottomTrailingRadius), tr = radius(topTrailingRadius)
    var path = Path()
    path.move(to: CGPoint(x: rect.minX + tl, y: rect.minY))
    path.addLine(to: CGPoint(x: rect.maxX - tr, y: rect.minY))
    path.addArc(
      center: CGPoint(x: rect.maxX - tr, y: rect.minY + tr), radius: tr,
      startAngle: .degrees(-90), endAngle: .degrees(0), clockwise: false)
    path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - br))
    path.addArc(
      center: CGPoint(x: rect.maxX - br, y: rect.maxY - br), radius: br,
      startAngle: .degrees(0), endAngle: .degrees(90), clockwise: false)
    path.addLine(to: CGPoint(x: rect.minX + bl, y: rect.maxY))
    path.addArc(
      center: CGPoint(x: rect.minX + bl, y: rect.maxY - bl), radius: bl,
      startAngle: .degrees(90), endAngle: .degrees(180), clockwise: false)
    path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + tl))
    path.addArc(
      center: CGPoint(x: rect.minX + tl, y: rect.minY + tl), radius: tl,
      startAngle: .degrees(180), endAngle: .degrees(270), clockwise: false)
    path.closeSubpath()
    return path
  }
}

/// Shadow for SwiftUI's iOS 16 `RectangleCornerRadii`.
struct RectangleCornerRadii: Equatable {
  var topLeading: CGFloat = 0
  var bottomLeading: CGFloat = 0
  var bottomTrailing: CGFloat = 0
  var topTrailing: CGFloat = 0
}

extension UnevenRoundedRectangle {
  init(cornerRadii: RectangleCornerRadii, style: RoundedCornerStyle = .circular) {
    self.init(
      topLeadingRadius: cornerRadii.topLeading,
      bottomLeadingRadius: cornerRadii.bottomLeading,
      bottomTrailingRadius: cornerRadii.bottomTrailing,
      topTrailingRadius: cornerRadii.topTrailing,
      style: style)
  }
}
