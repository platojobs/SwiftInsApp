import XCTest
@testable import SwiftInsApp

/// 相似图片推荐：排除自身、按比例 / 尺寸 / 作者评分、数量上限与结果确定性。
final class SimilarPhotoRecommenderTests: XCTestCase {

    func testExcludesCurrentPhoto() {
        let current = makePhoto(id: "1")
        let others = [current, makePhoto(id: "2"), makePhoto(id: "3")]

        let result = SimilarPhotoRecommender.recommend(for: current, from: others)

        XCTAssertEqual(result.map(\.id), ["2", "3"])
    }

    func testPrefersSameRatioOverSameAuthor() {
        let current = makePhoto(id: "1", author: "Ann", width: 1_000, height: 500)
        let sameRatio = makePhoto(id: "2", author: "Bob", width: 800, height: 400)
        let sameAuthor = makePhoto(id: "3", author: "Ann", width: 500, height: 500)

        let result = SimilarPhotoRecommender.recommend(
            for: current,
            from: [sameAuthor, sameRatio]
        )

        XCTAssertEqual(result.map(\.id), ["2", "3"], "同比例比同作者更相似")
    }

    func testScoresSameRatioWhenAuthorAndSizeMatch() {
        let current = makePhoto(id: "1", author: "Ann", width: 1_000, height: 500)
        let identical = makePhoto(id: "2", author: "Ann", width: 1_000, height: 500)
        let unrelated = makePhoto(id: "3", author: "Bob", width: 500, height: 1_000)

        XCTAssertGreaterThan(
            SimilarPhotoRecommender.score(current, identical),
            SimilarPhotoRecommender.score(current, unrelated)
        )
    }

    func testLimitsResultCount() {
        let current = makePhoto(id: "0")
        let candidates = (1...10).map { makePhoto(id: "\($0)") }

        let result = SimilarPhotoRecommender.recommend(for: current, from: candidates, limit: 3)

        XCTAssertEqual(result.count, 3)
    }

    func testZeroLimitReturnsEmpty() {
        let current = makePhoto(id: "0")

        XCTAssertTrue(
            SimilarPhotoRecommender.recommend(for: current, from: [makePhoto(id: "1")], limit: 0)
                .isEmpty
        )
    }

    func testEmptyCandidatesReturnEmpty() {
        XCTAssertTrue(
            SimilarPhotoRecommender.recommend(for: makePhoto(id: "1"), from: []).isEmpty
        )
    }

    func testEqualScoresAreOrderedByID() {
        let current = makePhoto(id: "1")
        let candidates = [makePhoto(id: "3"), makePhoto(id: "2")]

        let first = SimilarPhotoRecommender.recommend(for: current, from: candidates)
        let second = SimilarPhotoRecommender.recommend(for: current, from: candidates)

        XCTAssertEqual(first.map(\.id), ["2", "3"], "评分相同时按图片 ID 升序")
        XCTAssertEqual(first.map(\.id), second.map(\.id), "相同输入应得到相同结果")
    }

    private func makePhoto(
        id: String,
        author: String = "Ann",
        width: Int = 1_000,
        height: Int = 500
    ) -> Photo {
        let url = URL(string: "https://picsum.photos/id/\(id)/\(width)/\(height)")!
        return Photo(
            id: id,
            author: author,
            width: width,
            height: height,
            url: url,
            downloadUrl: url
        )
    }
}
