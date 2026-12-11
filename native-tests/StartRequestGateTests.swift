import XCTest
@testable import SurveyorRecording

final class StartRequestGateTests: XCTestCase {
  func testUninterruptedRequestCanComplete() throws {
    let gate = StartRequestGate()
    let token = try gate.request()
    XCTAssertNoThrow(try gate.validate(token))
    gate.complete(token)
    XCTAssertNoThrow(try gate.request())
  }

  func testStopBeforeRecordingExistsCancelsPermissionRequest() throws {
    let gate = StartRequestGate()
    let cancelled = try gate.request()
    gate.cancel()
    XCTAssertThrowsError(try gate.validate(cancelled))
    let current = try gate.request()
    gate.complete(cancelled)
    XCTAssertNoThrow(try gate.validate(current))
  }

  func testRejectsConcurrentPermissionRequests() throws {
    let gate = StartRequestGate()
    let token = try gate.request()
    XCTAssertThrowsError(try gate.request())
    XCTAssertNoThrow(try gate.validate(token))
  }
}
