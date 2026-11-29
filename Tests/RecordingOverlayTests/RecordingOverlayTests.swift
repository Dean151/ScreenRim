// MIT License
//
// Copyright (c) 2019 Thomas Durand
//
// Permission is hereby granted, free of charge, to any person obtaining a copy
// of this software and associated documentation files (the "Software"), to deal
// in the Software without restriction, including without limitation the rights
// to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
// copies of the Software, and to permit persons to whom the Software is
// furnished to do so, subject to the following conditions:
//
// The above copyright notice and this permission notice shall be included in all
// copies or substantial portions of the Software.
//
// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
// IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
// FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
// AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
// LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
// OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
// SOFTWARE.

import XCTest
@testable import RecordingOverlay

@MainActor
final class RecordingOverlayTests: XCTestCase {

    func testAutoretain() {
        weak var weakOverlay: RecordingOverlay?
        var overlay: RecordingOverlay? = RecordingOverlay()
        weakOverlay = overlay
        XCTAssertNotNil(weakOverlay)
        overlay = nil
        XCTAssertNil(weakOverlay, "An overlay that isn't shown shouldn't retain itself")

        overlay = RecordingOverlay()
        weakOverlay = overlay
        weakOverlay?.show()
        overlay = nil
        XCTAssertNotNil(weakOverlay, "A shown overlay should retain itself")

        weakOverlay?.hide(animated: false)
        XCTAssertNil(weakOverlay)
    }

    func testHideBeforeShow() {
        weak var weakOverlay: RecordingOverlay?
        autoreleasepool {
            let overlay = RecordingOverlay()
            weakOverlay = overlay
            overlay.hide(animated: false)
            overlay.hide()
            XCTAssertTrue(overlay.overlay.isHidden)
        }
        XCTAssertNil(weakOverlay)
    }

    func testAnimatedHide() {
        weak var weakOverlay: RecordingOverlay?
        weakOverlay = RecordingOverlay.show(animated: false)
        weakOverlay?.hide()
        XCTAssertNotNil(weakOverlay, "The overlay should stay alive while the hide animation runs")
        XCTAssertEqual(weakOverlay?.isVisible, false)
        waitUntil { weakOverlay == nil }
        XCTAssertNil(weakOverlay)
    }

    func testAnimatedHideWithoutBreathing() {
        let overlay = RecordingOverlay()
        overlay.isBreathing = false
        overlay.show()
        overlay.hide()
        waitUntil { overlay.overlay.isHidden }
        XCTAssertTrue(overlay.overlay.isHidden)
        XCTAssertNil(overlay.autoRetainer)
    }

    func testShowDuringHideAnimation() {
        let overlay = RecordingOverlay.show(animated: false)
        overlay.hide()
        overlay.show()
        // Outlast the interrupted hide animation (0.25s), which must not hide the overlay
        spinRunLoop(for: 0.5)
        XCTAssertTrue(overlay.isVisible)
        XCTAssertNotNil(overlay.autoRetainer)
        XCTAssertEqual(overlay.overlay.border.layer.borderWidth, overlay.length * 2)
        overlay.hide(animated: false)
    }

    func testHideShowHide() {
        let overlay = RecordingOverlay.show(animated: false)
        overlay.hide()
        overlay.show()
        overlay.hide()
        // The interrupted hide animation still calls its completion block. It must not end the second one.
        spinRunLoop(for: 0.05)
        XCTAssertFalse(overlay.overlay.isHidden, "The second hide animation should still be running")
        waitUntil { overlay.overlay.isHidden }
        XCTAssertNil(overlay.autoRetainer)
    }

    func testIsVisible() {
        let overlay = RecordingOverlay()
        XCTAssertFalse(overlay.isVisible)
        overlay.show(animated: false)
        XCTAssertTrue(overlay.isVisible)
        overlay.hide(animated: false)
        XCTAssertFalse(overlay.isVisible)
    }

    func testCornerRadiusOverride() {
        let overlay = RecordingOverlay()
        overlay.length = 5
        overlay.cornerRadius = 40
        XCTAssertEqual(borderRadii(of: overlay), CornerRadii(uniform: 45), "The border overflows the screen by its length")
        overlay.cornerRadius = 0
        XCTAssertEqual(borderRadii(of: overlay), CornerRadii(uniform: 0))
    }

    func testAutomaticCornerRadii() throws {
        guard #available(iOS 26.0, tvOS 26.0, *) else {
            throw XCTSkip("UIKit provides the window corners starting with iOS 26")
        }
        let overlay = RecordingOverlay()
        overlay.length = 5
        let window = overlay.overlay
        window.frame = window.screen.bounds
        window.layoutIfNeeded()
        let probe = window.cornersProbe
        let expected = CornerRadii(
            topLeft: probe.effectiveRadius(corner: .topLeft),
            topRight: probe.effectiveRadius(corner: .topRight),
            bottomLeft: probe.effectiveRadius(corner: .bottomLeft),
            bottomRight: probe.effectiveRadius(corner: .bottomRight)
        )
        XCTAssertEqual(window.automaticCornerRadii, expected)
        XCTAssertEqual(borderRadii(of: overlay), expected.map { $0 > 0 ? $0 + 5 : 0 })
        #if os(tvOS)
        XCTAssertEqual(expected, CornerRadii(uniform: 0))
        #endif
    }

    func testScreenCornersLookup() {
        // iPhone 16 Pro, in both orientations
        XCTAssertEqual(ScreenCorners.radius(nativeSize: CGSize(width: 1206, height: 2622), modelIdentifier: "iPhone17,1"), 62)
        XCTAssertEqual(ScreenCorners.radius(nativeSize: CGSize(width: 2622, height: 1206), modelIdentifier: "iPhone17,1"), 62)
        // iPhone 12 mini renders at a larger size, its native size tells it apart
        XCTAssertEqual(ScreenCorners.radius(nativeSize: CGSize(width: 1080, height: 2340), modelIdentifier: "iPhone13,1"), 44)
        // iPad Air and iPad (10th generation) share their screen size, not their corners
        XCTAssertEqual(ScreenCorners.radius(nativeSize: CGSize(width: 1640, height: 2360), modelIdentifier: "iPad13,16"), 18)
        XCTAssertEqual(ScreenCorners.radius(nativeSize: CGSize(width: 1640, height: 2360), modelIdentifier: "iPad13,18"), 25)
        XCTAssertEqual(ScreenCorners.radius(nativeSize: CGSize(width: 1640, height: 2360), modelIdentifier: nil), 18)
        // iPad Pro 13-inch (M4)
        XCTAssertEqual(ScreenCorners.radius(nativeSize: CGSize(width: 2064, height: 2752), modelIdentifier: "iPad16,5"), 30)
        // Unknown screen
        XCTAssertNil(ScreenCorners.radius(nativeSize: CGSize(width: 100, height: 200), modelIdentifier: nil))
    }

    func testModelIdentifier() {
        XCTAssertNotNil(ScreenCorners.modelIdentifier)
        XCTAssertFalse(ScreenCorners.modelIdentifier?.isEmpty ?? true)
    }

    func testBreathingAnimation() {
        let overlay = RecordingOverlay()
        let layer = overlay.overlay.border.layer
        XCTAssertNotNil(layer.animation(forKey: "breathe"))

        overlay.isBreathing = false
        XCTAssertNil(layer.animation(forKey: "breathe"))
        XCTAssertEqual(layer.speed, 1, "The show and hide animations must keep running")

        overlay.isBreathing = true
        XCTAssertNotNil(layer.animation(forKey: "breathe"))
    }

    func testInteractableViewsAreNotRetained() {
        let overlay = RecordingOverlay()
        let keptView = UIView()
        weak var releasedView: UIView?
        autoreleasepool {
            let view = UIView()
            releasedView = view
            overlay.disableInteractions(exceptFor: [keptView, view])
        }
        XCTAssertNil(releasedView)
        XCTAssertEqual(overlay.overlay.interactableViews, [keptView])
    }

    func testInteractionsStateSurvivesHiding() {
        let overlay = RecordingOverlay()
        overlay.disableInteractions()
        XCTAssertFalse(overlay.areInteractionsEnabled)
        overlay.show(animated: false)
        overlay.hide(animated: false)
        XCTAssertFalse(overlay.areInteractionsEnabled)
        overlay.enableInteractions()
        XCTAssertTrue(overlay.areInteractionsEnabled)
    }

    func testInteractableViewHitTesting() {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 300, height: 300))
        let container = UIView(frame: window.bounds)
        let button = UIButton(frame: CGRect(x: 0, y: 0, width: 100, height: 100))
        container.addSubview(button)
        window.addSubview(container)
        window.isHidden = false
        defer { window.isHidden = true }

        let overlay = RecordingOverlay()
        overlay.overlay.frame = window.frame
        overlay.overlay.isHidden = false
        defer { overlay.overlay.isHidden = true }
        overlay.disableInteractions(exceptFor: button)
        let point = CGPoint(x: 50, y: 50)
        XCTAssertIdentical(overlay.overlay.hitTest(point, with: nil), button)

        // A hidden ancestor makes the button unreachable
        container.isHidden = true
        XCTAssertIdentical(overlay.overlay.hitTest(point, with: nil), overlay.overlay)
        container.isHidden = false

        // So does a view covering it
        let cover = UIView(frame: window.bounds)
        window.addSubview(cover)
        XCTAssertIdentical(overlay.overlay.hitTest(point, with: nil), overlay.overlay)
        cover.removeFromSuperview()

        // Outside of the button, the overlay catches the event
        XCTAssertIdentical(overlay.overlay.hitTest(CGPoint(x: 200, y: 200), with: nil), overlay.overlay)
    }

    func testWindowLevel() {
        XCTAssertGreaterThan(RecordingOverlay().overlay.windowLevel, .normal)
    }

    /// The corner radii the border is drawn with
    private func borderRadii(of overlay: RecordingOverlay) -> CornerRadii {
        let border = overlay.overlay.border
        if #available(iOS 26.0, tvOS 26.0, *) {
            return CornerRadii(
                topLeft: border.effectiveRadius(corner: .topLeft),
                topRight: border.effectiveRadius(corner: .topRight),
                bottomLeft: border.effectiveRadius(corner: .bottomLeft),
                bottomRight: border.effectiveRadius(corner: .bottomRight)
            )
        }
        return CornerRadii(uniform: border.layer.cornerRadius)
    }

    /// Runs the main run loop until the condition is met, failing after the timeout
    private func waitUntil(timeout: TimeInterval = 5, file: StaticString = #filePath, line: UInt = #line, _ condition: () -> Bool) {
        let deadline = Date(timeIntervalSinceNow: timeout)
        while !condition() {
            guard Date() < deadline else {
                XCTFail("Condition not met after \(timeout)s", file: file, line: line)
                return
            }
            spinRunLoop(for: 0.01)
        }
    }

    private func spinRunLoop(for duration: TimeInterval) {
        RunLoop.main.run(until: Date(timeIntervalSinceNow: duration))
    }
}
