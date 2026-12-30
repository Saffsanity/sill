import Combine
import Foundation

/// News that only a chip, a light or the window strip shows, kept off the stream screen. Every view that watches `StreamClient`
/// is made again at each value it publishes, whatever the view reads: for a file's percentage ten times a second, for a
/// recording's clock once a second, for each window's new picture. That work is the main thread's, and a finger's next move
/// waits for it.
///
/// So such a value is an object of its own (`News`), drawn by what stands in a `Follows` alone. A value that the screen does go by
/// in part (whether a transfer runs, which phase a recording is in) says which part (`ScreenNews`), and `@Told` has its owner
/// publish for a change of that part only.
///
/// Pure but for Combine: compiled with Tests/checks/screen-news, which draws both in a window that is never shown.
protocol ScreenNews {
    /// Whether the stream screen looks the same with either: they differ, if at all, in what only the chip or the light shows.
    static func sameOnScreen(_ a: Self, _ b: Self) -> Bool
}

extension Optional: ScreenNews where Wrapped: ScreenNews {
    static func sameOnScreen(_ a: Wrapped?, _ b: Wrapped?) -> Bool {
        switch (a, b) {
        case (nil, nil): return true
        case (let a?, let b?): return Wrapped.sameOnScreen(a, b)
        default: return false
        }
    }
}

/// The screen goes by a recording's phase (the count, the light's corner, what waits for it); the light shows its clock.
extension RecordingStatus: ScreenNews {
    static func sameOnScreen(_ a: Self, _ b: Self) -> Bool { a.phase == b.phase }
}

/// The screen goes by which transfer there is and its phase; the chip shows how far it is.
extension OutgoingFiles: ScreenNews {
    static func sameOnScreen(_ a: Self, _ b: Self) -> Bool {
        var a = a
        a.acked = b.acked
        return a == b
    }
}

extension IncomingFiles: ScreenNews {
    static func sameOnScreen(_ a: Self, _ b: Self) -> Bool {
        var a = a
        a.written = b.written
        return a == b
    }
}

/// One such value, for those that show all of it. Main thread.
final class News<Value>: ObservableObject {
    @Published var value: Value
    init(_ value: Value) { self.value = value }
}

/// A property of an observed object as `@Published` is, but the object publishes only what changes the screen
/// (`ScreenNews.sameOnScreen`); `$property` is its `News`, which says every change.
@propertyWrapper struct Told<Value: ScreenNews> {
    let projectedValue: News<Value>
    init(wrappedValue: Value) { projectedValue = News(wrappedValue) }

    @available(*, unavailable, message: "only a property of an ObservableObject")
    var wrappedValue: Value { get { fatalError() } set { fatalError() } }

    static subscript<Owner: ObservableObject>(_enclosingInstance owner: Owner, wrapped _: ReferenceWritableKeyPath<Owner, Value>,
                                              storage storage: ReferenceWritableKeyPath<Owner, Self>) -> Value
    where Owner.ObjectWillChangePublisher == ObservableObjectPublisher {
        get { owner[keyPath: storage].projectedValue.value }
        set {
            let news = owner[keyPath: storage].projectedValue
            if !Value.sameOnScreen(news.value, newValue) { owner.objectWillChange.send() }
            news.value = newValue
        }
    }
}

/// What comes in a burst (over a hundred app icons as a session starts), told together: the first waits `after` for the rest.
struct Burst<Key: Hashable, Value> {
    static var after: TimeInterval { 0.1 }
    private(set) var waiting: [Key: Value] = [:]

    /// True for the first of a burst: whoever adds it takes them all `after` later.
    mutating func add(_ value: Value, for key: Key) -> Bool {
        defer { waiting[key] = value }
        return waiting.isEmpty
    }

    mutating func taken() -> [Key: Value] {
        defer { waiting = [:] }
        return waiting
    }
}
