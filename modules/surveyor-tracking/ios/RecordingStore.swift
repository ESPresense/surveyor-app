import Foundation

protocol RecordingSink: AnyObject {
  func write(_ data: Data) throws
  func close() throws
}

private final class FileRecordingSink: RecordingSink {
  private let handle: FileHandle

  init(url: URL) throws {
    handle = try FileHandle(forWritingTo: url)
  }

  func write(_ data: Data) throws {
    try handle.write(contentsOf: data)
    try handle.synchronize()
  }

  func close() throws {
    try handle.close()
  }
}

final class RecordingStore {
  private let directory: URL
  private let makeSink: (URL) throws -> RecordingSink
  private let writeLatest: (Data, URL) throws -> Void
  private var sink: RecordingSink?
  var isRecording: Bool { sink != nil }

  init(directory: URL,
       makeSink: @escaping (URL) throws -> RecordingSink = { try FileRecordingSink(url: $0) },
       writeLatest: @escaping (Data, URL) throws -> Void = { try $0.write(to: $1, options: .atomic) }) {
    self.directory = directory
    self.makeSink = makeSink
    self.writeLatest = writeLatest
  }

  func start(header: [String: Any]) throws {
    guard sink == nil else { throw RecordingStoreError.alreadyRecording }
    try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    let name = UUID().uuidString + ".jsonl"
    let url = directory.appendingPathComponent(name)
    guard FileManager.default.createFile(atPath: url.path, contents: nil) else {
      throw RecordingStoreError.notRecording
    }
    var candidate: RecordingSink?
    do {
      let opened = try makeSink(url)
      candidate = opened
      try opened.write(try line(header))
      let pointer = try JSONSerialization.data(withJSONObject: ["name": name])
      try writeLatest(pointer, directory.appendingPathComponent("latest.json"))
      sink = opened
    } catch {
      try? candidate?.close()
      try? FileManager.default.removeItem(at: url)
      throw error
    }
  }

  func latest() throws -> URL? {
    let pointer = directory.appendingPathComponent("latest.json")
    guard FileManager.default.fileExists(atPath: pointer.path) else { return nil }
    let record = try JSONSerialization.jsonObject(with: Data(contentsOf: pointer)) as? [String: String]
    guard let name = record?["name"], name == (name as NSString).lastPathComponent,
          name.hasSuffix(".jsonl") else { throw RecordingStoreError.invalidPointer }
    let url = directory.appendingPathComponent(name)
    guard FileManager.default.fileExists(atPath: url.path) else { return nil }
    return url
  }

  func append(_ record: [String: Any]) throws {
    guard let sink else { throw RecordingStoreError.notRecording }
    try sink.write(try line(record))
  }

  func finish(end: [String: Any]) throws {
    guard let opened = sink else { return }
    sink = nil
    var failures: [String] = []
    do { try opened.write(try line(end)) }
    catch { failures.append("end marker: " + error.localizedDescription) }
    do { try opened.close() }
    catch { failures.append("file close: " + error.localizedDescription) }
    if !failures.isEmpty { throw RecordingStoreError.finalization(failures.joined(separator: "; ")) }
  }

  private func line(_ record: [String: Any]) throws -> Data {
    var data = try JSONSerialization.data(withJSONObject: record, options: [.sortedKeys])
    data.append(0x0a)
    return data
  }
}

private enum RecordingStoreError: LocalizedError {
  case alreadyRecording, notRecording, invalidPointer, finalization(String)
  var errorDescription: String? {
    switch self {
    case .alreadyRecording: return "Finish the current recording first."
    case .notRecording: return "The survey recording could not be opened."
    case .invalidPointer: return "The latest recording index is invalid."
    case .finalization(let detail):
      return "Survey finalization failed (\(detail)). Previously saved poses remain recoverable."
    }
  }
}
