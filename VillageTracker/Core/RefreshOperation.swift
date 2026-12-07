import Foundation

enum TaskCancellation {
    static func isCancellation(_ error: Error) -> Bool {
        if error is CancellationError { return true }
        let failure = error as NSError
        return failure.domain == NSURLErrorDomain && failure.code == NSURLErrorCancelled
    }

    static func check(_ error: Error) throws {
        try Task.checkCancellation()
        if isCancellation(error) { throw CancellationError() }
    }
}

@MainActor
final class RefreshOperation {
    private var current: Task<Error?, Never>?

    // A refresh belongs to the model, so a redrawn or dismissed view can stop
    // waiting without cancelling the shared network and notification work.
    func run(_ operation: @escaping @MainActor () async throws -> Void) async -> Error? {
        if let current { return await current.value }
        let work = Task { @MainActor () -> Error? in
            defer { self.current = nil }
            do {
                try await operation()
                return nil
            } catch {
                return TaskCancellation.isCancellation(error) || Task.isCancelled ? nil : error
            }
        }
        current = work
        return await work.value
    }
}
