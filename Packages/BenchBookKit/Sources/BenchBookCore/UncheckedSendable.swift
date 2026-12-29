/// Carries a value that isn't marked Sendable on every platform across an
/// isolation boundary, where it's safe because nothing else touches it
/// meanwhile: a `CGImage` is Sendable on iOS but not macOS. One spelling
/// for both, without a warning on either.
public nonisolated struct UncheckedSendable<Value>: @unchecked Sendable {
    public let value: Value

    public init(_ value: Value) {
        self.value = value
    }
}
