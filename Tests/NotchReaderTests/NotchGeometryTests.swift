import XCTest
@testable import NotchReaderCore

final class NotchGeometryTests: XCTestCase {
    // 14" MacBook Pro in points (3024x1964 @2x): 1512x982, notch ~200pt, menu bar/safe top 32pt
    let screen14 = CGRect(x: 0, y: 0, width: 1512, height: 982)
    let left14 = CGRect(x: 0, y: 950, width: 656, height: 32)
    let right14 = CGRect(x: 856, y: 950, width: 656, height: 32)
    // 16" MacBook Pro: 1728x1117, notch ~204pt
    let screen16 = CGRect(x: 0, y: 0, width: 1728, height: 1117)
    let left16 = CGRect(x: 0, y: 1085, width: 762, height: 32)
    let right16 = CGRect(x: 966, y: 1085, width: 762, height: 32)

    func testNotchInfo14() {
        let info = NotchGeometry.notchInfo(screenFrame: screen14, auxLeft: left14, auxRight: right14, safeTop: 32, menuBarHeight: 32)
        XCTAssertTrue(info.hasNotch)
        XCTAssertEqual(info.notchWidth, 200)
        XCTAssertEqual(info.notchHeight, 32)
        XCTAssertEqual(info.notchCenterX, 756)
    }

    func testPanelFrame14Expanded() {
        let info = NotchGeometry.notchInfo(screenFrame: screen14, auxLeft: left14, auxRight: right14, safeTop: 32, menuBarHeight: 32)
        let lh = NotchGeometry.lineHeight(fontSize: 20)   // 29
        let l = NotchGeometry.panelLayout(info: info, sideExtension: 110, visibleLines: 3, lineHeight: lh, hoverHeight: 0, collapsed: false)
        XCTAssertEqual(l.frame.width, 420)                 // 200 + 2*110
        XCTAssertEqual(l.frame.height, 32 + 3 * lh + 16)   // notch + text area
        XCTAssertEqual(l.frame.maxY, 982)                  // flush with screen top
        XCTAssertEqual(l.frame.midX, 756)                  // centred on notch
        XCTAssertEqual(l.textArea.minY, 32)                // text starts below notch
        XCTAssertEqual(l.textArea.width, 420 - 48)
        XCTAssertEqual(l.notchHeight, 32)
        XCTAssertTrue(l.hasNotch)
    }

    func testPanelFrameGrowsWhenHovered() {
        let info = NotchGeometry.notchInfo(screenFrame: screen16, auxLeft: left16, auxRight: right16, safeTop: 32, menuBarHeight: 32)
        let lh = NotchGeometry.lineHeight(fontSize: 20)
        let a = NotchGeometry.panelLayout(info: info, sideExtension: 110, visibleLines: 3, lineHeight: lh, hoverHeight: 0, collapsed: false)
        let b = NotchGeometry.panelLayout(info: info, sideExtension: 110, visibleLines: 3, lineHeight: lh, hoverHeight: 34, collapsed: false)
        XCTAssertEqual(b.frame.height - a.frame.height, 34)
        XCTAssertEqual(a.frame.maxY, b.frame.maxY)
        XCTAssertEqual(b.frame.width, 424)
        XCTAssertEqual(b.frame.midX, 864)
    }

    func testCollapsedIsExactlyTheNotch() {
        let info = NotchGeometry.notchInfo(screenFrame: screen14, auxLeft: left14, auxRight: right14, safeTop: 32, menuBarHeight: 32)
        let l = NotchGeometry.panelLayout(info: info, sideExtension: 110, visibleLines: 3, lineHeight: 29, hoverHeight: 0, collapsed: true)
        XCTAssertEqual(l.frame, CGRect(x: 656, y: 950, width: 200, height: 32))
    }

    func testPillFallbackWithoutNotch() {
        let ext = CGRect(x: 1512, y: 0, width: 1920, height: 1080)
        let info = NotchGeometry.notchInfo(screenFrame: ext, auxLeft: nil, auxRight: nil, safeTop: 0, menuBarHeight: 25)
        XCTAssertFalse(info.hasNotch)
        XCTAssertEqual(info.notchHeight, 0)
        XCTAssertEqual(info.notchWidth, NotchGeometry.nominalNotchWidth)
        let lh: CGFloat = 29
        let l = NotchGeometry.panelLayout(info: info, sideExtension: 110, visibleLines: 3, lineHeight: lh, hoverHeight: 0, collapsed: false)
        XCTAssertEqual(l.frame.maxY, 1080 - 25 - 6)        // 6pt below the menu bar
        XCTAssertEqual(l.frame.height, 3 * lh + 16)        // no notch term
        XCTAssertEqual(l.frame.midX, 1512 + 960)
        XCTAssertEqual(l.textArea.minY, 0)
        XCTAssertFalse(l.hasNotch)
        let c = NotchGeometry.panelLayout(info: info, sideExtension: 110, visibleLines: 3, lineHeight: lh, hoverHeight: 0, collapsed: true)
        XCTAssertEqual(c.frame.size, .zero)
    }

    func testVisibleLinesChangesHeight() {
        let info = NotchGeometry.notchInfo(screenFrame: screen14, auxLeft: left14, auxRight: right14, safeTop: 32, menuBarHeight: 32)
        let a = NotchGeometry.panelLayout(info: info, sideExtension: 110, visibleLines: 3, lineHeight: 29, hoverHeight: 0, collapsed: false)
        let b = NotchGeometry.panelLayout(info: info, sideExtension: 110, visibleLines: 5, lineHeight: 29, hoverHeight: 0, collapsed: false)
        XCTAssertEqual(b.frame.height - a.frame.height, 58)
    }
}
