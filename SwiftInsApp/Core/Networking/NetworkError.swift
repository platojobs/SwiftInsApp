import Foundation

enum NetworkError: LocalizedError {
    case invalidStatusCode(Int)
    case emptyData
    case decodingFailed
    case underlying(Error)

    var errorDescription: String? {
        switch self {
        case .invalidStatusCode(let code):
            return localized("network.statusCode", code)
        case .emptyData:
            return localized("network.emptyData")
        case .decodingFailed:
            return localized("network.decoding")
        case .underlying(let error):
            return localized("network.failed", error.localizedDescription)
        }
    }
}
