import XCTest
@testable import VillageCore

final class RefreshOperationTests: XCTestCase {
    @MainActor
    func testCancelledViewStillCompletesTheModelRefresh() async throws {
        let refresh = RefreshOperation()
        let started = expectation(description: "Refresh started")
        var continuation: CheckedContinuation<Void, Never>?
        var completed = false
        let view = Task {
            await refresh.run {
                await withCheckedContinuation {
                    continuation = $0
                    started.fulfill()
                }
                try Task.checkCancellation()
                completed = true
            }
        }
        await fulfillment(of: [started], timeout: 2)
        let finish = try XCTUnwrap(continuation)
        view.cancel()
        finish.resume()
        let error = await view.value
        XCTAssertNil(error)
        XCTAssertTrue(completed, "Cancelling the view must not interrupt the model's refresh")
    }

    @MainActor
    func testOverlappingRefreshesShareOneOperation() async throws {
        let refresh = RefreshOperation()
        let started = expectation(description: "First refresh started")
        let joining = expectation(description: "Second caller joined")
        var continuation: CheckedContinuation<Void, Never>?
        var requests = 0
        let first = Task {
            await refresh.run {
                requests += 1
                await withCheckedContinuation {
                    continuation = $0
                    started.fulfill()
                }
            }
        }
        await fulfillment(of: [started], timeout: 2)
        let second = Task {
            joining.fulfill()
            return await refresh.run { requests += 1 }
        }
        await fulfillment(of: [joining], timeout: 2)
        try XCTUnwrap(continuation).resume()
        let firstError = await first.value
        let secondError = await second.value
        XCTAssertNil(firstError)
        XCTAssertNil(secondError)
        XCTAssertEqual(requests, 1)
    }

    @MainActor
    func testCancellationIsSilentAndTheNextRefreshCanRun() async {
        let refresh = RefreshOperation()
        let swiftCancellation = await refresh.run { throw CancellationError() }
        let urlCancellation = await refresh.run { throw URLError(.cancelled) }
        XCTAssertNil(swiftCancellation)
        XCTAssertNil(urlCancellation)
        var retried = false
        let retry = await refresh.run { retried = true }
        XCTAssertNil(retry)
        XCTAssertTrue(retried)
    }

    @MainActor
    func testNetworkAndStorageFailuresAreStillReported() async {
        let refresh = RefreshOperation()
        let tlsFailure = await refresh.run { throw URLError(.secureConnectionFailed) }
        XCTAssertEqual((tlsFailure as? URLError)?.code, .secureConnectionFailed)
        let storageFailure = await refresh.run { throw CocoaError(.fileReadCorruptFile) }
        XCTAssertEqual((storageFailure as? CocoaError)?.code, .fileReadCorruptFile)
        XCTAssertTrue(TaskCancellation.isCancellation(NSError(domain: NSURLErrorDomain, code: NSURLErrorCancelled)))
        XCTAssertFalse(TaskCancellation.isCancellation(NSError(domain: "OtherService", code: NSURLErrorCancelled)))
    }
}
