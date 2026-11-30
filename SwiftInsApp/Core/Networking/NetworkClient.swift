import Foundation

protocol NetworkClient {
    func request<T: Decodable>(_ target: PhotoAPI) async throws -> T
}
