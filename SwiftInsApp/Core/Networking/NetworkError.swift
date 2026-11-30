import Foundation

enum NetworkError: LocalizedError {
    case invalidStatusCode(Int)
    case emptyData
    case decodingFailed
    case underlying(Error)

    var errorDescription: String? {
        switch self {
        case .invalidStatusCode(let code):
            return "服务返回异常状态码：\(code)"
        case .emptyData:
            return "服务返回了空数据"
        case .decodingFailed:
            return "数据解析失败，请稍后重试"
        case .underlying(let error):
            return "网络请求失败：\(error.localizedDescription)"
        }
    }
}
