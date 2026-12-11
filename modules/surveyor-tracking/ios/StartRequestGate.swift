import Foundation

final class StartRequestGate {
  private var pending: UUID?

  func request() throws -> UUID {
    guard pending == nil else { throw StartRequestError.alreadyPending }
    let token = UUID()
    pending = token
    return token
  }

  func validate(_ token: UUID) throws {
    guard pending == token else { throw StartRequestError.cancelled }
  }

  func complete(_ token: UUID) {
    if pending == token { pending = nil }
  }

  func cancel() {
    pending = nil
  }
}

private enum StartRequestError: LocalizedError {
  case alreadyPending, cancelled
  var errorDescription: String? {
    switch self {
    case .alreadyPending: return "A survey start is already awaiting camera permission."
    case .cancelled: return "The survey start was cancelled."
    }
  }
}
