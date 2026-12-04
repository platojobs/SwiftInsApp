import Combine
import Foundation

@MainActor
final class PhotoDetailViewModel {

    @Published private(set) var photo: Photo
    @Published private(set) var isLoading = false
    @Published private(set) var errorMessage: String?

    private let service: any PhotoServiceProtocol
    private let photoID: String

    init(photo: Photo, service: any PhotoServiceProtocol = AppEnvironment.makePhotoService()) {
        self.photo = photo
        self.photoID = photo.id
        self.service = service
    }

    func load() async {
        guard !isLoading else { return }
        isLoading = true
        errorMessage = nil

        do {
            photo = try await service.fetchPhotoDetail(id: photoID)
        } catch {
            errorMessage = localized("detail.loadFallback")
        }

        isLoading = false
    }
}
