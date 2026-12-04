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

/// 通过启动参数切换数据源：UI 测试可注入固定的本地目录，避免依赖真实网络。
enum AppEnvironment {

    static var usesStubPhotoService: Bool {
        ProcessInfo.processInfo.arguments.contains("-uitest-stub-service")
    }

    static func makePhotoService() -> any PhotoServiceProtocol {
        usesStubPhotoService ? UITestPhotoService() : PhotoService()
    }
}

/// UI 测试用图片目录：数据量小且固定，离线也能稳定展示搜索结果。
struct UITestPhotoService: PhotoServiceProtocol {

    static let photos: [Photo] = (0..<6).map { index in
        let id = String(index)
        let url = URL(string: "https://picsum.photos/id/\(id)/600/600")!
        return Photo(
            id: id,
            author: "Alejandro Escamilla",
            width: 600,
            height: 600,
            url: url,
            downloadUrl: url
        )
    }

    func fetchPhotos(page: Int, limit: Int) async throws -> [Photo] {
        guard page == 1 else { return [] }
        return Array(Self.photos.prefix(limit))
    }

    func fetchPhotoDetail(id: String) async throws -> Photo {
        Self.photos.first(where: { $0.id == id }) ?? Self.photos[0]
    }
}
