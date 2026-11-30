import Foundation
import Moya

enum PhotoAPI {
    case list(page: Int, limit: Int)
    case detail(id: String)
}

extension PhotoAPI: TargetType {

    var baseURL: URL {
        URL(string: "https://picsum.photos")!
    }

    var path: String {
        switch self {
        case .list:
            return "/v2/list"
        case .detail(let id):
            return "/id/\(id)/info"
        }
    }

    var method: Moya.Method {
        .get
    }

    var task: Moya.Task {
        switch self {
        case .list(let page, let limit):
            return .requestParameters(
                parameters: ["page": page, "limit": limit],
                encoding: URLEncoding.default
            )
        case .detail:
            return .requestPlain
        }
    }

    var headers: [String: String]? {
        ["Accept": "application/json"]
    }
}
