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
        waitForAnimations()
        XCTAssertNil(weakOverlay)
    }

    func testAnimatedHideWithoutBreathing() {
        let overlay = RecordingOverlay()
        overlay.isAnimated = false
        overlay.show()
        overlay.hide()
        waitForAnimations()
        XCTAssertTrue(overlay.overlay.isHidden)
        XCTAssertNil(overlay.autoRetainer)
    }

    func testShowDuringHideAnimation() {
        let overlay = RecordingOverlay.show(animated: false)
        overlay.hide()
        overlay.show()
        waitForAnimations()
        XCTAssertFalse(overlay.overlay.isHidden)
        XCTAssertNotNil(overlay.autoRetainer)
        XCTAssertEqual(overlay.overlay.border.layer.borderWidth, overlay.length * 2)
        overlay.hide(animated: false)
    }

    func testBreathingAnimation() {
        let overlay = RecordingOverlay()
        let layer = overlay.overlay.border.layer
        XCTAssertNotNil(layer.animation(forKey: "breathe"))

        overlay.isAnimated = false
        XCTAssertNil(layer.animation(forKey: "breathe"))
        XCTAssertEqual(layer.speed, 1, "The show and hide animations must keep running")

        overlay.isAnimated = true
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

    func testWindowLevel() {
        XCTAssertGreaterThan(RecordingOverlay().overlay.windowLevel, .normal)
    }

    /// Waits longer than the default Core Animation duration (0.25s)
    private func waitForAnimations() {
        let expectation = expectation(description: "Animations finished")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 2)
    }
}
