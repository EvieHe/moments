import XCTest
import UIKit
@testable import MomentsPersonal

final class JournalBrowseContentTests: XCTestCase {
    func testCalendarOneMarkTimelineVarietyAndNoInventedDuplicates() {
        var page = PersonalPage()
        let first = PersonalLayer(sticker: "coffee", at: .center)
        let chosen = PersonalLayer(sticker: "flower", at: .center)
        let copy = PersonalLayer(sticker: "flower", at: .center)
        let photo = PersonalLayer(sticker: "photo", at: .center, kind: .photo)
        let text = PersonalLayer(sticker: "", at: .center, kind: .text, content: "记得今天")
        page.items = [first, chosen, copy, photo, text]
        page.representative = chosen.id
        XCTAssertEqual(JournalBrowseContent.calendarMark(page)?.id, chosen.id)
        XCTAssertEqual(JournalBrowseContent.timelineMedia(page).map(\.id), [chosen.id, photo.id, first.id])
        page.items = [photo, text]
        XCTAssertEqual(JournalBrowseContent.calendarMark(page)?.id, photo.id)
        XCTAssertEqual(JournalBrowseContent.timelineMedia(page).map(\.id), [photo.id])
        page.items = [text]
        XCTAssertNil(JournalBrowseContent.calendarMark(page))
        XCTAssertTrue(JournalBrowseContent.timelineMedia(page).isEmpty)
    }

    func testTimelineMonthBoundariesAndEditorialSizing() {
        XCTAssertTrue(JournalBrowseContent.startsMonth("2026-12-04", previous: nil))
        XCTAssertFalse(JournalBrowseContent.startsMonth("2026-12-01", previous: "2026-12-04"))
        XCTAssertTrue(JournalBrowseContent.startsMonth("2026-11-30", previous: "2026-12-01"))
        XCTAssertTrue(JournalBrowseContent.startsMonth("2025-12-31", previous: "2026-12-01"))
        let sticker = PersonalLayer(sticker: "cup", at: .center)
        var portrait = PersonalLayer(sticker: "portrait", at: .center, kind: .photo)
        portrait.photoAspect = 0.6
        var landscape = PersonalLayer(sticker: "landscape", at: .center, kind: .photo)
        landscape.photoAspect = 2
        XCTAssertEqual(JournalBrowseContent.editorialHeight([]), 0)
        XCTAssertLessThan(JournalBrowseContent.editorialHeight([sticker]), JournalBrowseContent.editorialHeight([portrait]))
        XCTAssertGreaterThan(JournalBrowseContent.editorialHeight([portrait]), JournalBrowseContent.editorialHeight([landscape]))
        XCTAssertEqual(JournalBrowseContent.editorialHeight([sticker, portrait]), 150)
    }

    func testDailyBannerPrefersUniqueStickersWithoutChangingPage() {
        var page = PersonalPage()
        let first = PersonalLayer(sticker: "coffee", at: .center)
        let copy = PersonalLayer(sticker: "coffee", at: .center)
        let second = PersonalLayer(sticker: "bagel", at: .center)
        let photo = PersonalLayer(sticker: "photo", at: .center, kind: .photo)
        page.items = [first, copy, second, photo]
        page.representative = second.id
        XCTAssertEqual(JournalBrowseContent.bannerMedia(page).map(\.id), [second.id, first.id])
        XCTAssertEqual(page.items, [first, copy, second, photo])
    }

    func testResponsiveCoverAndBrowseCardSuppression() {
        for width in [CGFloat(320), 375, 390, 430] {
            let viewport = CGSize(width: width, height: 600)
            let cover = JournalBrowseContent.coverSize(viewport)
            XCTAssertEqual(cover.width, width - 40, accuracy: 0.001)
            XCTAssertEqual(cover.height, 584, accuracy: 0.001)
        }
        var layer = PersonalLayer(sticker: "coffee", at: .center)
        layer.edge = .card
        XCTAssertEqual(JournalBrowseContent.browseEdge(layer), .white)
        XCTAssertEqual(layer.displayEdge, .card)
    }

    @MainActor
    func testLongNarrowCoverShowsReadableFirstViewportWithoutRearranging() {
        var page = PersonalPage()
        let first = PersonalLayer(sticker: "coffee", at: LayerPoint(x: 0.5, y: 0.4))
        let last = PersonalLayer(sticker: "flower", at: LayerPoint(x: 0.5, y: 8))
        page.items = [first, last]
        let available = CGSize(width: 340, height: 390)
        let full = JournalBrowseContent.coverBoard(page, available: available)
        let preview = JournalBrowseContent.coverPreviewBoard(page, available: available)
        XCTAssertGreaterThan(preview.unit, full.unit)
        XCTAssertLessThanOrEqual(preview.size.height, available.height + 0.001)
        XCTAssertEqual(JournalStaticCanvas.visibleItems(page.items, board: preview, height: preview.size.height).map(\.id), [first.id])
        XCTAssertEqual(page.items, [first, last])
    }

    @MainActor
    func testCoverFitsAllAuthoredObjectsAcrossExpandedBoardWithoutChangingCoordinates() {
        var page = PersonalPage()
        var first = PersonalLayer(sticker: "coffee", at: LayerPoint(x: -2, y: 1))
        first.angle = 32
        let last = PersonalLayer(sticker: "flower", at: LayerPoint(x: 3, y: 7))
        let note = PersonalLayer(sticker: "", at: LayerPoint(x: 0.5, y: 0.5), kind: .text, content: "今天")
        page.items = [first, last, note]
        let original = page.items
        let board = JournalBrowseContent.coverBoard(page, available: CGSize(width: 340, height: 390))
        XCTAssertLessThanOrEqual(board.size.width, 340.001)
        XCTAssertLessThanOrEqual(board.size.height, 390.001)
        XCTAssertEqual(JournalStaticCanvas.visibleItems(page.items, board: board, height: board.size.height).map(\.id), original.map(\.id))
        for item in page.items {
            let roundTrip = board.logical(board.local(item.at))
            XCTAssertEqual(roundTrip.x, item.at.x, accuracy: 0.000001)
            XCTAssertEqual(roundTrip.y, item.at.y, accuracy: 0.000001)
        }
        XCTAssertEqual(page.items, original)
    }
}
