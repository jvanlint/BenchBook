import Foundation

/// Runs blocking work (reading and writing files, decoding images, hashing,
/// zipping) off the main actor. This is the one way the app does it.
///
/// Unlike `Task.detached`, the work stays part of the caller's task: it
/// runs at the caller's priority, keeps task-local values, and a check for
/// cancellation inside it sees the caller being cancelled, e.g. when its
/// view goes away.
public nonisolated enum BlockingWork {
    @concurrent
    public static func run<T: Sendable>(_ work: @Sendable () throws -> T) async rethrows -> T {
        try work()
    }

    /// Runs at `priority` instead of the caller's. For work that waits on
    /// system threads that run at a lower priority, such as ImageIO's
    /// decoders, where waiting from higher up is a priority inversion.
    @concurrent
    public static func run<T: Sendable>(priority: TaskPriority, _ work: @escaping @Sendable () throws -> T) async throws -> T {
        try await withThrowingTaskGroup(of: T.self) { group in
            group.addTask(priority: priority) { try work() }
            guard let result = try await group.next() else { throw CancellationError() }
            return result
        }
    }
}
