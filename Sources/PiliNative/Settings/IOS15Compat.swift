import AVFoundation
import ObjectiveC
import SwiftUI
import UIKit

// iOS 15 backports for SwiftUI modifiers that only exist on iOS 16/17.
// Call sites were renamed to the `pili*` spellings; each wrapper calls the real
// system API where it exists (iOS 16+ behaviour unchanged) and degrades on
// iOS 15 as noted per wrapper and in docs/ios15.md.

// MARK: - Shared argument types

enum PiliVisibility {
  case automatic, visible, hidden

  @available(iOS 16, *)
  var system: Visibility {
    switch self {
    case .automatic: return .automatic
    case .visible: return .visible
    case .hidden: return .hidden
    }
  }

  @available(iOS 16, *)
  var scrollSystem: ScrollIndicatorVisibility {
    switch self {
    case .automatic: return .automatic
    case .visible: return .visible
    case .hidden: return .hidden
    }
  }
}

enum PiliToolbarPlacement {
  case navigationBar, tabBar, bottomBar

  @available(iOS 16, *)
  var system: ToolbarPlacement {
    switch self {
    case .navigationBar: return .navigationBar
    case .tabBar: return .tabBar
    case .bottomBar: return .bottomBar
    }
  }
}

enum PiliPresentationDetent {
  case medium, large
  case height(CGFloat)
  case fraction(CGFloat)

  @available(iOS 16, *)
  var system: PresentationDetent {
    switch self {
    case .medium: return .medium
    case .large: return .large
    case .height(let value): return .height(value)
    case .fraction(let value): return .fraction(value)
    }
  }
}

enum PiliScrollDismissMode {
  case automatic, never, immediately, interactively

  @available(iOS 16, *)
  var system: ScrollDismissesKeyboardMode {
    switch self {
    case .automatic: return .automatic
    case .never: return .never
    case .immediately: return .immediately
    case .interactively: return .interactively
    }
  }

  var keyboardDismissMode: UIScrollView.KeyboardDismissMode {
    switch self {
    case .automatic, .never: return .none
    case .immediately: return .onDrag
    case .interactively: return .interactive
    }
  }
}

enum PiliMenuOrder {
  case automatic, fixed
}

enum PiliPresentationAdaptation {
  case automatic, none, popover, sheet, fullScreenCover

  @available(iOS 16.4, *)
  var system: PresentationAdaptation {
    switch self {
    case .automatic: return .automatic
    case .none: return .none
    case .popover: return .popover
    case .sheet: return .sheet
    case .fullScreenCover: return .fullScreenCover
    }
  }
}

enum PiliScrollBounce {
  case automatic, always, basedOnSize
}

enum PiliTitleDisplayMode {
  case automatic, inline, large, inlineLarge

  var navigationBar: NavigationBarItem.TitleDisplayMode {
    switch self {
    case .automatic: return .automatic
    case .inline, .inlineLarge: return .inline
    case .large: return .large
    }
  }
}

// MARK: - UIKit scroll-view probe (iOS 15 fallbacks)
//
// Several iOS 16/17 scroll modifiers have no SwiftUI equivalent on iOS 15, but
// the underlying UIScrollView can be configured directly. The probe sits in
// the background of the modified view and finds the nearest scroll view
// (ancestor first, then the shallowest descendant), like PlatformCompat's
// LegacyScrollObserver.

struct PiliScrollProbe: UIViewRepresentable {
  let configure: (UIScrollView) -> Void

  func makeUIView(context: Context) -> Probe {
    let probe = Probe()
    probe.isUserInteractionEnabled = false
    probe.backgroundColor = .clear
    probe.configure = configure
    return probe
  }

  func updateUIView(_ probe: Probe, context: Context) {
    probe.configure = configure
    probe.attachSoon()
  }

  static func dismantleUIView(_ probe: Probe, coordinator: ()) { probe.detach() }

  final class Probe: UIView {
    var configure: ((UIScrollView) -> Void)?
    private weak var scroll: UIScrollView?

    override func didMoveToWindow() {
      super.didMoveToWindow()
      if window == nil { detach() } else { attachSoon() }
    }

    override func layoutSubviews() {
      super.layoutSubviews()
      if scroll == nil { attachSoon() }
    }

    func attachSoon() {
      guard window != nil else { return }
      DispatchQueue.main.async { [weak self] in self?.attach() }
    }

    func detach() { scroll = nil }

    private func attach() {
      guard window != nil else { return }
      if let scroll {
        configure?(scroll)
        return
      }
      var ancestor = superview
      for _ in 0..<8 {
        guard let view = ancestor else { break }
        if let scroll = view as? UIScrollView {
          self.scroll = scroll
          configure?(scroll)
          return
        }
        if let found = Self.firstScrollView(in: view, depth: 0) {
          self.scroll = found
          configure?(found)
          return
        }
        ancestor = view.superview
      }
    }

    private static func firstScrollView(in view: UIView, depth: Int) -> UIScrollView? {
      guard depth < 6 else { return nil }
      for child in view.subviews {
        if let scroll = child as? UIScrollView { return scroll }
      }
      for child in view.subviews {
        if let found = firstScrollView(in: child, depth: depth + 1) { return found }
      }
      return nil
    }
  }
}

extension View {
  func piliScrollProbe(_ configure: @escaping (UIScrollView) -> Void) -> some View {
    background(PiliScrollProbe(configure: configure).frame(width: 0, height: 0))
  }
}

// MARK: - Navigation (iOS 16)

extension View {
  /// `navigationDestination(item:)`; on iOS 15 a hidden programmatic link.
  @ViewBuilder
  func piliNavigationDestination<Item: Hashable, Destination: View>(
    item: Binding<Item?>,
    @ViewBuilder destination: @escaping (Item) -> Destination
  ) -> some View {
    if #available(iOS 17, *) {
      navigationDestination(item: item, destination: destination)
    } else {
      background(
        NavigationLink(
          isActive: Binding(
            get: { item.wrappedValue != nil },
            set: { if !$0 { item.wrappedValue = nil } })
        ) {
          if let value = item.wrappedValue {
            destination(value)
          }
        } label: {
          EmptyView()
        }
        .hidden())
    }
  }

  /// `navigationDestination(isPresented:)`; on iOS 15 a hidden programmatic link.
  @ViewBuilder
  func piliNavigationDestination<Destination: View>(
    isPresented: Binding<Bool>,
    @ViewBuilder destination: @escaping () -> Destination
  ) -> some View {
    if #available(iOS 16, *) {
      navigationDestination(isPresented: isPresented, destination: destination)
    } else {
      background(
        NavigationLink(isActive: isPresented) {
          destination()
        } label: {
          EmptyView()
        }
        .hidden())
    }
  }

  /// `navigationDestination(for:)`; value links are rewritten to classic
  /// destination links for iOS 15, so this is a no-op there.
  @ViewBuilder
  func piliNavigationDestination<Value: Hashable, Destination: View>(
    for type: Value.Type,
    @ViewBuilder destination: @escaping (Value) -> Destination
  ) -> some View {
    if #available(iOS 16, *) {
      navigationDestination(for: type, destination: destination)
    } else {
      self
    }
  }
}

// MARK: - Toolbar (iOS 16/17)

extension View {
  /// `toolbar(_:for:)` visibility; on iOS 15 the navigation bar uses
  /// `navigationBarHidden` and the tab bar is hidden through UIKit.
  @ViewBuilder
  func piliToolbarVisibility(
    _ visibility: PiliVisibility, for placement: PiliToolbarPlacement
  ) -> some View {
    if #available(iOS 16, *) {
      toolbar(visibility.system, for: placement.system)
    } else if placement == .navigationBar {
      navigationBarHidden(visibility == .hidden)
    } else {
      background(
        PiliTabBarVisibilityProbe(hidden: visibility == .hidden)
          .frame(width: 0, height: 0))
    }
  }

  /// `toolbarBackground(_:for:)` with a visibility; iOS 15 keeps the system bar.
  @ViewBuilder
  func piliToolbarBackground(
    _ visibility: PiliVisibility, for placement: PiliToolbarPlacement
  ) -> some View {
    if #available(iOS 16, *) {
      toolbarBackground(visibility.system, for: placement.system)
    } else {
      self
    }
  }

  /// `toolbarBackground(_:for:)` with a color; iOS 15 keeps the system bar.
  @ViewBuilder
  func piliToolbarBackground(
    _ color: Color, for placement: PiliToolbarPlacement
  ) -> some View {
    if #available(iOS 16, *) {
      toolbarBackground(color, for: placement.system)
    } else {
      self
    }
  }

  /// `toolbarColorScheme(_:for:)`; iOS 15 keeps the system bar.
  @ViewBuilder
  func piliToolbarColorScheme(
    _ scheme: ColorScheme?, for placement: PiliToolbarPlacement
  ) -> some View {
    if #available(iOS 16, *) {
      toolbarColorScheme(scheme, for: placement.system)
    } else {
      self
    }
  }

  /// `toolbarTitleDisplayMode(_:)` (iOS 17); iOS 15 uses the navigation-bar spelling.
  @ViewBuilder
  func piliToolbarTitleDisplayMode(_ mode: PiliTitleDisplayMode) -> some View {
    if #available(iOS 17, *) {
      switch mode {
      case .automatic: toolbarTitleDisplayMode(.automatic)
      case .inline: toolbarTitleDisplayMode(.inline)
      case .large: toolbarTitleDisplayMode(.large)
      case .inlineLarge: toolbarTitleDisplayMode(.inlineLarge)
      }
    } else {
      navigationBarTitleDisplayMode(mode.navigationBar)
    }
  }
}

private struct PiliTabBarVisibilityProbe: UIViewControllerRepresentable {
  let hidden: Bool

  func makeUIViewController(context: Context) -> Probe {
    let probe = Probe()
    probe.hidden = hidden
    return probe
  }

  func updateUIViewController(_ probe: Probe, context: Context) {
    probe.hidden = hidden
    probe.apply()
  }

  final class Probe: UIViewController {
    var hidden = false

    override func loadView() {
      view = UIView()
      view.isUserInteractionEnabled = false
    }

    override func viewWillAppear(_ animated: Bool) {
      super.viewWillAppear(animated)
      apply()
    }

    override func viewDidAppear(_ animated: Bool) {
      super.viewDidAppear(animated)
      apply()
    }

    func apply() {
      guard isViewLoaded, view.window != nil else { return }
      tabBarController?.tabBar.isHidden = hidden
      navigationController?.tabBarController?.tabBar.isHidden = hidden
    }
  }
}

extension ToolbarItemPlacement {
  /// `.bottomBar` is iOS 16+; on iOS 15 bottom-bar items ride in the
  /// navigation bar's primary-action slot so they stay reachable.
  static var piliBottomBar: ToolbarItemPlacement {
    if #available(iOS 16, *) { return .bottomBar }
    return .primaryAction
  }
}

// MARK: - Presentation (iOS 16/16.4)
//
// On iOS 15 sheets are full-height with the system background and drag
// indicator; the content itself is unchanged.

extension View {
  @ViewBuilder
  func piliPresentationDetents(_ detents: [PiliPresentationDetent]) -> some View {
    if #available(iOS 16, *) {
      presentationDetents(Set(detents.map(\.system)))
    } else {
      self
    }
  }

  @ViewBuilder
  func piliPresentationDragIndicator(_ visibility: PiliVisibility) -> some View {
    if #available(iOS 16, *) {
      presentationDragIndicator(visibility.system)
    } else {
      self
    }
  }

  @ViewBuilder
  func piliPresentationBackground(_ color: Color) -> some View {
    if #available(iOS 16.4, *) {
      presentationBackground(color)
    } else {
      self
    }
  }

  @ViewBuilder
  func piliPresentationCompactAdaptation(_ adaptation: PiliPresentationAdaptation) -> some View {
    if #available(iOS 16.4, *) {
      presentationCompactAdaptation(adaptation.system)
    } else {
      self
    }
  }
}

// MARK: - Scroll modifiers (iOS 16/17)

extension View {
  @ViewBuilder
  func piliScrollContentBackground(_ visibility: PiliVisibility) -> some View {
    if #available(iOS 16, *) {
      scrollContentBackground(visibility.system)
    } else if visibility == .hidden {
      piliScrollProbe { scroll in
        scroll.backgroundColor = .clear
        if let table = scroll as? UITableView {
          table.backgroundColor = .clear
          table.backgroundView = nil
        }
      }
    } else {
      self
    }
  }

  @ViewBuilder
  func piliScrollDismissesKeyboard(_ mode: PiliScrollDismissMode) -> some View {
    if #available(iOS 16, *) {
      scrollDismissesKeyboard(mode.system)
    } else {
      piliScrollProbe { $0.keyboardDismissMode = mode.keyboardDismissMode }
    }
  }

  @ViewBuilder
  func piliScrollIndicators(_ visibility: PiliVisibility) -> some View {
    if #available(iOS 16, *) {
      scrollIndicators(visibility.scrollSystem)
    } else {
      piliScrollProbe { scroll in
        scroll.showsHorizontalScrollIndicator = visibility != .hidden
        scroll.showsVerticalScrollIndicator = visibility != .hidden
      }
    }
  }

  /// `scrollClipDisabled` (iOS 17); on iOS 15 the scroll view stops clipping.
  @ViewBuilder
  func piliScrollClipDisabled(_ disabled: Bool = true) -> some View {
    if #available(iOS 17, *) {
      scrollClipDisabled(disabled)
    } else {
      piliScrollProbe { $0.clipsToBounds = !disabled }
    }
  }

  /// `scrollBounceBehavior` (iOS 16.4); on iOS 15 via alwaysBounce flags.
  @ViewBuilder
  func piliScrollBounceBehavior(_ behavior: PiliScrollBounce, axes: Axis.Set) -> some View {
    if #available(iOS 16.4, *) {
      switch behavior {
      case .automatic: scrollBounceBehavior(.automatic, axes: axes)
      case .always: scrollBounceBehavior(.always, axes: axes)
      case .basedOnSize: scrollBounceBehavior(.basedOnSize, axes: axes)
      }
    } else {
      piliScrollProbe { scroll in
        let always = behavior == .always
        if axes.contains(.horizontal) { scroll.alwaysBounceHorizontal = always }
        if axes.contains(.vertical) { scroll.alwaysBounceVertical = always }
      }
    }
  }

  /// `defaultScrollAnchor` (iOS 17); iOS 15 scroll views start at the top.
  @ViewBuilder
  func piliDefaultScrollAnchor(_ anchor: UnitPoint) -> some View {
    if #available(iOS 17, *) {
      defaultScrollAnchor(anchor)
    } else {
      self
    }
  }

  /// `scrollTargetLayout` (iOS 17); only meaningful with target behavior.
  @ViewBuilder
  func piliScrollTargetLayout() -> some View {
    if #available(iOS 17, *) {
      scrollTargetLayout()
    } else {
      self
    }
  }

  /// `scrollTargetBehavior(.paging)` (iOS 17); on iOS 15 the underlying
  /// scroll view pages natively (pages are container-sized).
  @ViewBuilder
  func piliScrollTargetBehaviorPaging() -> some View {
    if #available(iOS 17, *) {
      scrollTargetBehavior(.paging)
    } else {
      piliScrollProbe { scroll in
        scroll.isPagingEnabled = true
        scroll.decelerationRate = .fast
      }
    }
  }

  /// `containerRelativeFrame` (iOS 17); on iOS 15 the view fills the
  /// container along the given axes.
  @ViewBuilder
  func piliContainerRelativeFrame(_ axes: Axis.Set) -> some View {
    if #available(iOS 17, *) {
      containerRelativeFrame(axes)
    } else {
      frame(
        maxWidth: axes.contains(.horizontal) ? .infinity : nil,
        maxHeight: axes.contains(.vertical) ? .infinity : nil)
    }
  }

  /// `containerRelativeFrame(_:alignment:)` with a length transform (iOS 17);
  /// on iOS 15 the container width is measured with a geometry reader.
  @ViewBuilder
  func piliContainerRelativeFrame(
    _ axes: Axis.Set, alignment: Alignment = .center,
    _ length: @escaping (CGFloat, Axis) -> CGFloat
  ) -> some View {
    if #available(iOS 17, *) {
      containerRelativeFrame(axes, alignment: alignment, length)
    } else {
      modifier(PiliContainerRelativeFrameModifier(axes: axes, alignment: alignment, length: length))
    }
  }

  /// `safeAreaPadding` (iOS 17); on iOS 15 plain padding approximates it.
  @ViewBuilder
  func piliSafeAreaPadding(_ edges: Edge.Set = .all, _ length: CGFloat? = nil) -> some View {
    if #available(iOS 17, *) {
      safeAreaPadding(edges, length)
    } else {
      padding(edges, length)
    }
  }

  @ViewBuilder
  func piliSafeAreaPadding(_ insets: EdgeInsets) -> some View {
    if #available(iOS 17, *) {
      safeAreaPadding(insets)
    } else {
      padding(insets)
    }
  }

  /// `listSectionSpacing` (iOS 17); iOS 15 lists keep system spacing.
  @ViewBuilder
  func piliListSectionSpacing(_ spacing: CGFloat) -> some View {
    if #available(iOS 17, *) {
      listSectionSpacing(spacing)
    } else {
      self
    }
  }

  /// `menuOrder` (iOS 16); iOS 15 menus keep system order.
  @ViewBuilder
  func piliMenuOrder(_ order: PiliMenuOrder) -> some View {
    if #available(iOS 16, *) {
      menuOrder(order == .fixed ? .fixed : .automatic)
    } else {
      self
    }
  }
}

private struct PiliContainerRelativeFrameModifier: ViewModifier {
  let axes: Axis.Set
  let alignment: Alignment
  let length: (CGFloat, Axis) -> CGFloat
  @State private var container: CGSize = .zero

  func body(content: Content) -> some View {
    content
      .frame(
        width: axes.contains(.horizontal) && container.width > 0
          ? length(container.width, .horizontal) : nil,
        height: axes.contains(.vertical) && container.height > 0
          ? length(container.height, .vertical) : nil,
        alignment: alignment)
      .background(
        GeometryReader { proxy in
          Color.clear
            .onAppear { container = proxy.size }
            .onChange(of: proxy.size) { container = $0 }
        })
  }
}

// MARK: - Symbol effects and content transitions (iOS 16/17)

struct PiliSymbolEffect {
  enum Kind {
    case variableColorIterative
    case drawOn
    case bounce
    case pulse
  }

  let kind: Kind

  struct VariableColor {
    var iterative: PiliSymbolEffect { PiliSymbolEffect(kind: .variableColorIterative) }
    var cumulative: PiliSymbolEffect { PiliSymbolEffect(kind: .variableColorIterative) }
  }

  static var variableColor: VariableColor { VariableColor() }
  static var drawOn: PiliSymbolEffect { PiliSymbolEffect(kind: .drawOn) }
  static var bounce: PiliSymbolEffect { PiliSymbolEffect(kind: .bounce) }
  static var pulse: PiliSymbolEffect { PiliSymbolEffect(kind: .pulse) }
}

struct PiliSymbolEffectOptions {
  let repeating: Bool
  static var repeating: PiliSymbolEffectOptions { .init(repeating: true) }
  static var nonRepeating: PiliSymbolEffectOptions { .init(repeating: false) }
  static var `default`: PiliSymbolEffectOptions { .init(repeating: false) }
}

struct PiliContentTransition {
  enum Kind {
    case symbolReplace
    case numericText(Double?)
    case opacity
    case identity
  }

  let kind: Kind

  struct SymbolEffectKind {
    static var replace: SymbolEffectKind { SymbolEffectKind() }
  }

  static func symbolEffect(_ kind: SymbolEffectKind) -> PiliContentTransition {
    PiliContentTransition(kind: .symbolReplace)
  }

  static func numericText(value: Double? = nil) -> PiliContentTransition {
    PiliContentTransition(kind: .numericText(value))
  }

  static var opacity: PiliContentTransition { PiliContentTransition(kind: .opacity) }
  static var identity: PiliContentTransition { PiliContentTransition(kind: .identity) }
}

extension View {
  /// `symbolEffect` (iOS 17); iOS 15 symbols stay static.
  @ViewBuilder
  func piliSymbolEffect(
    _ effect: PiliSymbolEffect,
    options: PiliSymbolEffectOptions = .default,
    isActive: Bool = true
  ) -> some View {
    if #available(iOS 17, *) {
      switch effect.kind {
      case .variableColorIterative:
        symbolEffect(
          .variableColor.iterative,
          options: options.repeating ? .repeating : .nonRepeating, isActive: isActive)
      case .bounce:
        symbolEffect(.bounce, options: options.repeating ? .repeating : .nonRepeating, isActive: isActive)
      case .pulse:
        symbolEffect(.pulse, options: options.repeating ? .repeating : .nonRepeating, isActive: isActive)
      case .drawOn:
        if #available(iOS 26, *) {
          symbolEffect(.drawOn, isActive: isActive)
        } else {
          self
        }
      }
    } else {
      self
    }
  }

  /// `contentTransition` (iOS 16, symbol replace iOS 17); iOS 15 changes
  /// apply without the transition (surrounding animations still run).
  @ViewBuilder
  func piliContentTransition(_ transition: PiliContentTransition) -> some View {
    switch transition.kind {
    case .symbolReplace:
      if #available(iOS 17, *) {
        contentTransition(.symbolEffect(.replace))
      } else {
        self
      }
    case .numericText(let value):
      if #available(iOS 17, *) {
        contentTransition(.numericText(value: value ?? 0))
      } else if #available(iOS 16, *) {
        contentTransition(.numericText())
      } else {
        self
      }
    case .opacity:
      if #available(iOS 16, *) {
        contentTransition(.opacity)
      } else {
        self
      }
    case .identity:
      self
    }
  }

  /// `sensoryFeedback(.selection, trigger:)` (iOS 17); iOS 15 uses the
  /// selection feedback generator directly.
  @ViewBuilder
  func piliSensoryFeedbackSelection<Trigger: Equatable>(trigger: Trigger) -> some View {
    if #available(iOS 17, *) {
      sensoryFeedback(.selection, trigger: trigger)
    } else {
      onChange(of: trigger) { _ in
        UISelectionFeedbackGenerator().selectionChanged()
      }
    }
  }
}

// MARK: - onChange with old/new values (iOS 17)
//
// Same spelling as the iOS 17 API; the iOS 15 deployment target makes the
// system overload unavailable, so this backport is the candidate that
// resolves. Implemented over the iOS 15 one-parameter onChange.

extension View {
  func onChange<V: Equatable>(
    of value: V, initial: Bool = false,
    _ action: @escaping (_ oldValue: V, _ newValue: V) -> Void
  ) -> some View {
    modifier(PiliOnChangeModifier(value: value, initial: initial, action: action))
  }
}

private struct PiliOnChangeModifier<V: Equatable>: ViewModifier {
  let value: V
  let initial: Bool
  let action: (V, V) -> Void
  @State private var previous: V?
  @State private var appeared = false

  func body(content: Content) -> some View {
    content
      .onAppear {
        if !appeared {
          appeared = true
          previous = value
          if initial { action(value, value) }
        }
      }
      .onChange(of: value) { newValue in
        let oldValue = previous ?? newValue
        previous = newValue
        action(oldValue, newValue)
      }
  }
}

// MARK: - onGeometryChange (iOS 18 spelling used by the app)

extension View {
  /// `onGeometryChange(for:of:action:)` via a background geometry reader.
  func piliOnGeometryChange<T: Equatable>(
    for type: T.Type,
    of transform: @escaping (GeometryProxy) -> T,
    action: @escaping (T) -> Void
  ) -> some View {
    background(
      GeometryReader { proxy in
        Color.clear
          .onAppear { action(transform(proxy)) }
          .onChange(of: transform(proxy)) { action($0) }
      })
  }
}

// MARK: - Animations (iOS 17 spring presets)

extension Animation {
  static func piliSmooth(duration: Double = 0.5, extraBounce: Double = 0) -> Animation {
    if #available(iOS 17, *) {
      return .smooth(duration: duration, extraBounce: extraBounce)
    }
    return .spring(response: duration, dampingFraction: 1 - extraBounce * 0.5)
  }

  static var piliSmooth: Animation { piliSmooth() }

  static func piliSnappy(duration: Double = 0.5, extraBounce: Double = 0) -> Animation {
    if #available(iOS 17, *) {
      return .snappy(duration: duration, extraBounce: extraBounce)
    }
    return .spring(response: duration, dampingFraction: 0.85 - extraBounce * 0.5)
  }

  static var piliSnappy: Animation { piliSnappy() }

  static func piliBouncy(duration: Double = 0.5, extraBounce: Double = 0) -> Animation {
    if #available(iOS 17, *) {
      return .bouncy(duration: duration, extraBounce: extraBounce)
    }
    return .spring(response: duration, dampingFraction: 0.7 - extraBounce * 0.5)
  }

  static var piliBouncy: Animation { piliBouncy() }
}

// MARK: - Multiline text field (TextField axis, iOS 16)

struct PiliAxisTextField: View {
  private let title: String
  @Binding private var text: String

  init(_ title: String, text: Binding<String>) {
    self.title = title
    self._text = text
  }

  var body: some View {
    if #available(iOS 16, *) {
      TextField(title, text: $text, axis: .vertical)
    } else {
      ZStack(alignment: .topLeading) {
        if text.isEmpty {
          Text(title).foregroundStyle(.secondary)
            .padding(.top, 8)
            .allowsHitTesting(false)
        }
        TextEditor(text: $text)
          .frame(minHeight: 36)
          .padding(.horizontal, -4)
      }
    }
  }
}

extension View {
  /// `lineLimit(_ range:)` (iOS 16); iOS 15 uses the upper bound.
  @ViewBuilder
  func piliLineLimit(_ range: ClosedRange<Int>) -> some View {
    if #available(iOS 16, *) {
      lineLimit(range)
    } else {
      lineLimit(range.upperBound)
    }
  }
}

extension View {
  /// `formStyle(.grouped)` (iOS 16); iOS 15 forms use the inset-grouped list.
  @ViewBuilder
  func piliFormStyleGrouped() -> some View {
    if #available(iOS 16, *) {
      formStyle(.grouped)
    } else {
      listStyle(.insetGrouped)
    }
  }
}

extension View {
  /// `scrollPosition(id:anchor:)` (iOS 17). iOS 15 has no programmatic
  /// scroll-position binding; paging probes still snap, but the binding
  /// is not driven by scrolling (see docs/ios15.md).
  @ViewBuilder
  func piliScrollPosition<ID: Hashable>(id: Binding<ID?>, anchor: UnitPoint? = nil) -> some View {
    if #available(iOS 17, *) {
      scrollPosition(id: id, anchor: anchor)
    } else {
      self
    }
  }

  /// `lineLimit(_:reservesSpace:)` (iOS 16); iOS 15 keeps the limit only.
  @ViewBuilder
  func piliLineLimit(_ limit: Int, reservesSpace: Bool) -> some View {
    if #available(iOS 16, *) {
      lineLimit(limit, reservesSpace: reservesSpace)
    } else {
      lineLimit(limit)
    }
  }

  /// `focusable(_:)` (iOS 17); no-op on iOS 15, where hardware-keyboard
  /// control is already disabled (no onKeyPress).
  @ViewBuilder
  func piliFocusable(_ isFocusable: Bool) -> some View {
    if #available(iOS 17, *) {
      focusable(isFocusable)
    } else {
      self
    }
  }

  /// `focusEffectDisabled()` (iOS 17); no-op on iOS 15.
  @ViewBuilder
  func piliFocusEffectDisabled() -> some View {
    if #available(iOS 17, *) {
      focusEffectDisabled()
    } else {
      self
    }
  }
}

// MARK: - Round 4 compile fixes (iOS 16/17 APIs found by CI)

extension View {
  /// `buttonBorderShape(.circle)` (iOS 17); iOS 15 uses a capsule, which is
  /// circular on the square icon buttons that use this.
  @ViewBuilder
  func piliButtonBorderShapeCircle() -> some View {
    if #available(iOS 17, *) {
      buttonBorderShape(.circle)
    } else {
      buttonBorderShape(.capsule)
    }
  }

  /// `menuStyle(.button)` (iOS 16); iOS 15 keeps the automatic menu style.
  @ViewBuilder
  func piliMenuStyleButton() -> some View {
    if #available(iOS 16, *) {
      menuStyle(.button)
    } else {
      self
    }
  }

  /// `persistentSystemOverlays(.hidden)` (iOS 16); no-op on iOS 15, where
  /// the home indicator follows the system's own auto-hide.
  @ViewBuilder
  func piliPersistentSystemOverlaysHidden() -> some View {
    if #available(iOS 16, *) {
      persistentSystemOverlays(.hidden)
    } else {
      self
    }
  }

  /// `alignmentGuide(.listRowSeparatorLeading)` (iOS 16); iOS 15 keeps the
  /// system separator inset.
  @ViewBuilder
  func piliListRowSeparatorLeading(_ value: CGFloat) -> some View {
    if #available(iOS 16, *) {
      alignmentGuide(.listRowSeparatorLeading) { _ in value }
    } else {
      self
    }
  }

  /// `fontWeight(_:)` (iOS 16); iOS 15 keeps the inherited weight.
  @ViewBuilder
  func piliFontWeight(_ weight: Font.Weight) -> some View {
    if #available(iOS 16, *) {
      fontWeight(weight)
    } else {
      self
    }
  }

  /// `italic(_:)` (iOS 16); iOS 15 keeps the upright face.
  @ViewBuilder
  func piliItalic(_ active: Bool = true) -> some View {
    if #available(iOS 16, *) {
      italic(active)
    } else {
      self
    }
  }

  /// `contextMenu(menuItems:preview:)` (iOS 16); iOS 15 shows the menu
  /// without the preview card.
  @ViewBuilder
  func piliContextMenuPreview<Menu: View, Preview: View>(
    @ViewBuilder menuItems: () -> Menu,
    @ViewBuilder preview: () -> Preview
  ) -> some View {
    if #available(iOS 16, *) {
      contextMenu(menuItems: menuItems, preview: preview)
    } else {
      contextMenu(menuItems: menuItems)
    }
  }

  /// `onTapGesture(count:coordinateSpace:perform:)` (iOS 16). iOS 15 uses a
  /// zero-distance drag to learn the tap location; double taps are timed
  /// manually. Simultaneous so pans on the same surface keep working.
  func piliOnTapGesture(count: Int = 1, perform: @escaping (CGPoint) -> Void) -> some View {
    modifier(PiliLocationTapModifier(count: count, perform: perform))
  }
}

private struct PiliLocationTapModifier: ViewModifier {
  let count: Int
  let perform: (CGPoint) -> Void
  @State private var lastTap: Date?

  @ViewBuilder
  func body(content: Content) -> some View {
    if #available(iOS 16, *) {
      content.onTapGesture(count: count, coordinateSpace: .local, perform: perform)
    } else {
      content.simultaneousGesture(
        DragGesture(minimumDistance: 0).onEnded { value in
          // A drag that travelled is a pan, not a tap.
          guard abs(value.translation.width) < 12, abs(value.translation.height) < 12
          else { return }
          if count <= 1 {
            perform(value.location)
          } else {
            let now = Date()
            if let lastTap, now.timeIntervalSince(lastTap) < 0.35 {
              self.lastTap = nil
              perform(value.location)
            } else {
              lastTap = now
            }
          }
        })
    }
  }
}

extension Color {
  /// `Color.gradient` (iOS 16); iOS 15 fills with the flat colour.
  var piliGradient: AnyShapeStyle {
    if #available(iOS 16, *) {
      return AnyShapeStyle(gradient)
    }
    return AnyShapeStyle(self)
  }
}

/// Keyframe pop (iOS 17 `keyframeAnimator`); iOS 15 scales up and springs
/// back when the trigger changes.
struct PiliPopModifier<Trigger: Equatable>: ViewModifier {
  let trigger: Trigger
  let peak: CGFloat
  @State private var scale: CGFloat = 1

  @ViewBuilder
  func body(content: Content) -> some View {
    if #available(iOS 17, *) {
      content.keyframeAnimator(initialValue: CGFloat(1), trigger: trigger) { view, value in
        view.scaleEffect(value)
      } keyframes: { _ in
        KeyframeTrack {
          CubicKeyframe(peak, duration: 0.12)
          SpringKeyframe(1, duration: 0.42, spring: .bouncy(duration: 0.42, extraBounce: 0.2))
        }
      }
    } else {
      content
        .scaleEffect(scale)
        .onChange(of: trigger) { _ in
          withAnimation(.easeOut(duration: 0.12)) { scale = peak }
          DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
            withAnimation(.spring(response: 0.42, dampingFraction: 0.6)) { scale = 1 }
          }
        }
    }
  }
}

extension AVPlayer {
  private static var piliDefaultRateKey: UInt8 = 0

  /// `AVPlayer.defaultRate` (iOS 16); iOS 15 stores the requested rate on
  /// the player itself so transport code reads back what it set.
  var piliDefaultRate: Float {
    get {
      if #available(iOS 16, *) {
        return defaultRate
      }
      if let stored = objc_getAssociatedObject(self, &Self.piliDefaultRateKey) as? NSNumber {
        return stored.floatValue
      }
      return rate > 0 ? rate : 1
    }
    set {
      if #available(iOS 16, *) {
        defaultRate = newValue
      } else {
        objc_setAssociatedObject(
          self, &Self.piliDefaultRateKey, NSNumber(value: newValue),
          .OBJC_ASSOCIATION_RETAIN_NONATOMIC)
      }
    }
  }
}
