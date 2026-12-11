import Foundation
import XCTest
@testable import SurveyorRecording

final class RecordingStoreTests: XCTestCase {
  private var directory: URL!

  override func setUpWithError() throws {
    directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
  }

  override func tearDownWithError() throws {
    try FileManager.default.removeItem(at: directory)
  }

  func testLatestSurvivesRestartAndClockMovingBackwards() throws {
    let first = RecordingStore(directory: directory)
    try first.start(header: ["startedAt": 200])
    let oldURL = try XCTUnwrap(first.latest())
    try first.finish(end: ["type": "end"])
    let second = RecordingStore(directory: directory)
    try second.start(header: ["startedAt": 100])
    let newURL = try XCTUnwrap(second.latest())
    XCTAssertNotEqual(oldURL, newURL)
    try second.finish(end: ["type": "end"])
    XCTAssertEqual(try RecordingStore(directory: directory).latest(), newURL)
    XCTAssertTrue(FileManager.default.fileExists(atPath: oldURL.path))
  }

  func testFailedStartupRollsBackOpenHeaderAndIndexFailures() throws {
    let previous = RecordingStore(directory: directory)
    try previous.start(header: ["startedAt": 1])
    let previousURL = try previous.latest()
    try previous.finish(end: ["type": "end"])
    let headerFailure = FailingSink()
    headerFailure.failWrite = true
    let indexFailure = FailingSink()
    let stores = [
      RecordingStore(directory: directory, makeSink: { _ in throw Failure.injected }),
      RecordingStore(directory: directory, makeSink: { _ in headerFailure }),
      RecordingStore(directory: directory, makeSink: { _ in indexFailure },
        writeLatest: { _, _ in throw Failure.injected })
    ]
    for store in stores {
      XCTAssertThrowsError(try store.start(header: ["startedAt": 2]))
      XCTAssertFalse(store.isRecording)
      XCTAssertEqual(try store.latest(), previousURL)
      let files = try FileManager.default.contentsOfDirectory(at: directory,
        includingPropertiesForKeys: nil).filter { $0.pathExtension == "jsonl" }
      XCTAssertEqual(files.count, 1)
    }
    XCTAssertTrue(headerFailure.closed)
    XCTAssertTrue(indexFailure.closed)
  }

  func testFinalizationAttemptsCloseAndReportsBothFailures() throws {
    let sink = FailingSink()
    let store = RecordingStore(directory: directory, makeSink: { _ in sink })
    try store.start(header: ["type": "session"])
    try store.append(["type": "pose"])
    let saved = sink.writes
    sink.failWrite = true
    sink.failClose = true
    XCTAssertThrowsError(try store.finish(end: ["type": "end"])) { error in
      XCTAssertTrue(error.localizedDescription.contains("end marker"))
      XCTAssertTrue(error.localizedDescription.contains("file close"))
    }
    XCTAssertTrue(sink.closed)
    XCTAssertFalse(store.isRecording)
    XCTAssertEqual(sink.writes, saved)
    XCTAssertNotNil(try store.latest())
  }

  func testSuccessfulRecordingRemainsRecoverableWithoutEndMarker() throws {
    let store = RecordingStore(directory: directory)
    try store.start(header: ["type": "session"])
    try store.append(["type": "pose"])
    let url = try XCTUnwrap(RecordingStore(directory: directory).latest())
    let lines = try String(contentsOf: url, encoding: .utf8).split(separator: "\n")
    XCTAssertEqual(lines.count, 2)
    try store.finish(end: ["type": "end"])
  }

  func testEndWriteAndCloseFailuresAreIndividuallyReported() throws {
    for failWrite in [true, false] {
      let sink = FailingSink()
      let store = RecordingStore(directory: directory, makeSink: { _ in sink })
      try store.start(header: ["type": "session"])
      sink.failWrite = failWrite
      sink.failClose = !failWrite
      XCTAssertThrowsError(try store.finish(end: ["type": "end"]))
      XCTAssertTrue(sink.closed)
      XCTAssertFalse(store.isRecording)
    }
  }
}

private enum Failure: Error { case injected }
private final class FailingSink: RecordingSink {
  var failWrite = false
  var failClose = false
  var closed = false
  var writes: [Data] = []
  func write(_ data: Data) throws {
    if failWrite { throw Failure.injected }
    writes.append(data)
  }
  func close() throws {
    closed = true
    if failClose { throw Failure.injected }
  }
}
