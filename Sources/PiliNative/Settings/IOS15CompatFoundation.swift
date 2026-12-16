import Foundation

// iOS 15 backport: `Duration` and `ContinuousClock` are iOS 16+ in Foundation.
// The app uses them pervasively for sleeps and timing, so this module carries
// minimal versions with the same surface the call sites use. These shadow the
// Foundation types inside this module on every OS; behavior matches for the
// operations used here (comparisons, arithmetic, components, sleeping).
// See docs/ios15.md.

struct Duration: Comparable, Hashable, Sendable {
  var secondsValue: Double

  static let zero = Duration(secondsValue: 0)

  static func seconds(_ value: Double) -> Duration { Duration(secondsValue: value) }
  static func seconds(_ value: Int) -> Duration { Duration(secondsValue: Double(value)) }
  static func milliseconds(_ value: Double) -> Duration { Duration(secondsValue: value / 1_000) }
  static func milliseconds(_ value: Int) -> Duration { Duration(secondsValue: Double(value) / 1_000) }
  static func microseconds(_ value: Double) -> Duration { Duration(secondsValue: value / 1_000_000) }
  static func microseconds(_ value: Int) -> Duration { Duration(secondsValue: Double(value) / 1_000_000) }
  static func nanoseconds(_ value: Int64) -> Duration { Duration(secondsValue: Double(value) / 1_000_000_000) }

  var components: (seconds: Int64, attoseconds: Int64) {
    let whole = Int64(secondsValue.rounded(.towardZero))
    let fraction = secondsValue - Double(whole)
    return (whole, Int64((fraction * 1e18).rounded()))
  }

  static func < (lhs: Duration, rhs: Duration) -> Bool { lhs.secondsValue < rhs.secondsValue }
  static func + (lhs: Duration, rhs: Duration) -> Duration {
    Duration(secondsValue: lhs.secondsValue + rhs.secondsValue)
  }
  static func - (lhs: Duration, rhs: Duration) -> Duration {
    Duration(secondsValue: lhs.secondsValue - rhs.secondsValue)
  }
  static func += (lhs: inout Duration, rhs: Duration) { lhs = lhs + rhs }
  static func -= (lhs: inout Duration, rhs: Duration) { lhs = lhs - rhs }
  static prefix func - (value: Duration) -> Duration { Duration(secondsValue: -value.secondsValue) }
  static func * (lhs: Duration, rhs: Double) -> Duration { Duration(secondsValue: lhs.secondsValue * rhs) }
  static func / (lhs: Duration, rhs: Double) -> Duration { Duration(secondsValue: lhs.secondsValue / rhs) }
}

struct ContinuousClock: Sendable {
  struct Instant: Comparable, Hashable, Sendable {
    var uptime: TimeInterval

    static var now: Instant { Instant(uptime: ProcessInfo.processInfo.systemUptime) }

    func duration(to other: Instant) -> Duration {
      Duration(secondsValue: other.uptime - uptime)
    }

    func advanced(by duration: Duration) -> Instant { self + duration }

    static func < (lhs: Instant, rhs: Instant) -> Bool { lhs.uptime < rhs.uptime }
    static func + (lhs: Instant, rhs: Duration) -> Instant {
      Instant(uptime: lhs.uptime + rhs.secondsValue)
    }
    static func - (lhs: Instant, rhs: Duration) -> Instant {
      Instant(uptime: lhs.uptime - rhs.secondsValue)
    }
    static func - (lhs: Instant, rhs: Instant) -> Duration {
      Duration(secondsValue: lhs.uptime - rhs.uptime)
    }
    static func += (lhs: inout Instant, rhs: Duration) { lhs = lhs + rhs }
  }

  var now: Instant { .now }
  static var now: Instant { .now }
}

extension Task where Success == Never, Failure == Never {
  static func sleep(for duration: Duration) async throws {
    let nanoseconds = UInt64(max(0, duration.secondsValue) * 1_000_000_000)
    try await sleep(nanoseconds: nanoseconds)
  }

  static func sleep(until deadline: ContinuousClock.Instant, clock: ContinuousClock) async throws {
    let remaining = ContinuousClock.now.duration(to: deadline)
    if remaining > .zero {
      try await sleep(for: remaining)
    }
  }
}
