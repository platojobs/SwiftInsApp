import Foundation

protocol PhotoServiceProtocol {
    func fetchPhotos(page: Int, limit: Int) async throws -> [Photo]
    func fetchPhotoDetail(id: String) async throws -> Photo
}

struct PhotoService: PhotoServiceProtocol {

    private let client: NetworkClient

    init(client: NetworkClient = MoyaNetworkClient()) {
        self.client = client
    }

    func fetchPhotos(page: Int, limit: Int) async throws -> [Photo] {
        try await client.request(.list(page: page, limit: limit))
    }

    func fetchPhotoDetail(id: String) async throws -> Photo {
        try await client.request(.detail(id: id))
    }
}
