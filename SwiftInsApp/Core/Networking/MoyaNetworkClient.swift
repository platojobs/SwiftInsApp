import Foundation
import Moya

struct MoyaNetworkClient: NetworkClient {

    private let provider: MoyaProvider<PhotoAPI>
    private let decoder: JSONDecoder

    init(provider: MoyaProvider<PhotoAPI>? = nil) {
        self.provider = provider ?? MoyaProvider<PhotoAPI>(
            plugins: [
                NetworkLoggerPlugin(configuration: .init(logOptions: [.requestMethod, .requestHeaders]))
            ]
        )

        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        self.decoder = decoder
    }

    func request<T: Decodable>(_ target: PhotoAPI) async throws -> T {
        let response = try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Response, Error>) in
            provider.request(target) { result in
                switch result {
                case .success(let response):
                    continuation.resume(returning: response)
                case .failure(let error):
                    continuation.resume(throwing: NetworkError.underlying(error))
                }
            }
        }

        guard (200..<300).contains(response.statusCode) else {
            throw NetworkError.invalidStatusCode(response.statusCode)
        }

        guard !response.data.isEmpty else {
            throw NetworkError.emptyData
        }

        do {
            return try decoder.decode(T.self, from: response.data)
        } catch {
            throw NetworkError.decodingFailed
        }
    }
}
