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


import UIKit

// MARK: Public interface of the API

/// Interface exposing a few helpers to show an overlay quickly
@MainActor
public final class RecordingOverlay {

    var autoRetainer: RecordingOverlay?
    let overlay: RecordingOverlayWindow
    weak var previousKeyWindow: UIWindow?

    /// True while the hide animation runs. The overlay is still visible during that time.
    var isHiding = false

    /// Identifies the latest hide animation, so the completion of an interrupted one is ignored.
    var hideGeneration = 0

    /// Initialize an overlay for the provided window scene
    /// - Parameter windowScene: The scene the overlay is displayed in.
    ///   When nil, the overlay attaches to the active window scene when it is shown.
    public init(windowScene: UIWindowScene? = nil) {
        self.overlay = RecordingOverlayWindow(overlayScene: windowScene)
    }

    /// Will initialize and show the overlay
    /// - Parameter windowScene: The scene the overlay is displayed in.
    ///   When nil, the overlay attaches to the active window scene.
    /// - Parameter animated: Should the overlay appear with an animation?
    @discardableResult
    public static func show(on windowScene: UIWindowScene? = nil, animated: Bool = true) -> RecordingOverlay {
        return RecordingOverlay(windowScene: windowScene).show(animated: animated)
    }

    /// The window scene the overlay is displayed in.
    /// Nil until the overlay is shown, unless a scene was provided at initialization.
    public var windowScene: UIWindowScene? {
        get {
            return overlay.windowScene
        }
        set {
            overlay.windowScene = newValue
        }
    }

    /// Will show the overlay if not already shown
    /// - Parameter animated: Should the overlay appear with an animation?
    @discardableResult
    public func show(animated: Bool = true) -> RecordingOverlay {
        let isAppearing = overlay.isHidden || isHiding
        // When interrupting a hide animation, grow the border back from where it is
        let currentWidth = isHiding ? overlay.border.layer.presentation()?.borderWidth ?? 0 : 0
        cancelHiding()

        attachToSceneIfNeeded()
        overlay.update()
        autoRetainer = self

        CATransaction.begin()
        overlay.isHidden = false
        if animated && isAppearing {
            overlay.border.layer.add(animation(from: currentWidth, to: length * 2), forKey: "apparition")
        }
        CATransaction.commit()

        if !overlay.areInteractionsEnabled {
            makeOverlayKey()
        }
        return self
    }

    /// Will hide the overlay if already shown.
    /// - Parameter animated: Should the overlay disappear with an animation?
    public func hide(animated: Bool = true) {
        guard animated, !overlay.isHidden else {
            didHide()
            return
        }
        guard !isHiding else {
            return
        }

        isHiding = true
        hideGeneration += 1
        let generation = hideGeneration
        CATransaction.begin()
        CATransaction.setCompletionBlock({ [weak self] in
            // Core Animation calls the completion block on the main thread
            MainActor.assumeIsolated {
                // show() may have interrupted this animation, and hide() may have started another one since.
                // An interrupted animation still calls its completion block.
                guard let self = self, self.isHiding, self.hideGeneration == generation else {
                    return
                }
                self.didHide()
            }
        })
        overlay.border.layer.borderWidth = 0 // Make it 0 border for it stays hidden at the end
        overlay.border.layer.add(animation(from: length * 2, to: 0), forKey: "disparition")
        CATransaction.commit()
    }

    /// The current color of the overlay
    public var color: UIColor {
        get {
            return overlay.color
        }
        set {
            overlay.color = newValue
        }
    }

    /// The length of the border for the overlay
    public var length: CGFloat {
        get {
            return overlay.length
        }
        set {
            overlay.length = newValue
        }
    }

    /// Is the overlay on screen? False once a hide animation has started.
    public var isVisible: Bool {
        return !overlay.isHidden && !isHiding
    }

    /// Should the overlay "breathe", by slowly pulsing its opacity?
    /// This doesn't affect the show and hide animations.
    public var isBreathing: Bool {
        get {
            return overlay.isBreathing
        }
        set {
            overlay.isBreathing = newValue
        }
    }

    /// The animated state of the overlay
    @available(*, deprecated, renamed: "isBreathing")
    public var isAnimated: Bool {
        get {
            return isBreathing
        }
        set {
            isBreathing = newValue
        }
    }

    /// The corner radius of the screen, that the border follows.
    /// When nil, it's guessed from the device safe area on iOS, and is 0 on tvOS.
    /// Set it if the automatic value doesn't match the device screen.
    public var cornerRadius: CGFloat? {
        get {
            return overlay.cornerRadius
        }
        set {
            overlay.cornerRadius = newValue
        }
    }

    /// Are all the interactions underneath the layer enabled?
    /// If returning false, some views may still have interactions enabled depending on the whitelist.
    public var areInteractionsEnabled: Bool {
        return overlay.areInteractionsEnabled
    }

    /// Forbid any interaction to go through the recording layer.
    /// Please note that the whitelisted views list will be overridden.
    /// When the overlay is hidden, this takes effect the next time it is shown.
    /// - Parameter view: a whitelisted view that will receive events
    public func disableInteractions(exceptFor view: UIView?) {
        disableInteractions(exceptFor: [view].compactMap { $0 })
    }

    /// Forbid any interaction to go through the recording layer.
    /// Please note that the whitelisted views list will be overridden.
    /// When the overlay is hidden, this takes effect the next time it is shown.
    /// - Parameter views: whitelisted views that will receive events. They are not retained.
    public func disableInteractions(exceptFor views: [UIView] = []) {
        overlay.interactableViews = views
        overlay.areInteractionsEnabled = false
        makeOverlayKey()
    }

    /// Will re-allow the interactions to go through the recording layer.
    /// This will not erase the whitelisted views list
    public func enableInteractions() {
        overlay.areInteractionsEnabled = true
        restoreKeyWindow()
    }
}

// MARK: Private helpers

extension RecordingOverlay {
    func animation(from: CGFloat, to: CGFloat) -> CAAnimation {
        let animation = CABasicAnimation(keyPath: "borderWidth")
        animation.timingFunction = .init(name: to > from ? .easeOut : .easeIn)
        animation.fromValue = from
        animation.toValue = to
        return animation
    }

    /// Stops a running hide animation, if any, and keeps the overlay shown
    func cancelHiding() {
        isHiding = false
        overlay.border.layer.removeAnimation(forKey: "disparition")
    }

    /// Makes the overlay the key window, so it captures the interactions. Only when it's visible.
    func makeOverlayKey() {
        guard !overlay.isHidden, let keyWindow = overlay.windowScene?.keyWindow else {
            return
        }
        if keyWindow !== overlay {
            previousKeyWindow = keyWindow
        }
        overlay.makeKey()
    }

    func attachToSceneIfNeeded() {
        if overlay.windowScene == nil {
            overlay.windowScene = RecordingOverlay.activeWindowScene()
        }
    }

    func restoreKeyWindow() {
        if overlay.isKeyWindow {
            previousKeyWindow?.makeKey()
        }
        previousKeyWindow = nil
    }

    func didHide() {
        cancelHiding()
        restoreKeyWindow()
        overlay.isHidden = true
        autoRetainer = nil
    }

    /// The scene the user is most likely looking at.
    static func activeWindowScene() -> UIWindowScene? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        return scenes.first { $0.activationState == .foregroundActive }
            ?? scenes.first { $0.activationState == .foregroundInactive }
            ?? scenes.first
    }
}

// MARK: Private subclass of UIWindow

final class RecordingOverlayWindow: UIWindow {

    /// The view drawing the border. It overflows the window by `length` on every side,
    /// so only half of its border is visible on screen.
    let border = UIView()

    var length: CGFloat = 6 {
        didSet {
            update()
        }
    }

    var color: UIColor = .red {
        didSet {
            update()
        }
    }

    var isBreathing: Bool = true {
        didSet {
            update()
        }
    }

    /// Overrides the automatic screen corner radius
    var cornerRadius: CGFloat? {
        didSet {
            layoutBorder()
        }
    }

    var areInteractionsEnabled: Bool = true

    /// Views that still receive the events when interactions are disabled. They are not retained.
    var interactableViews: [UIView] {
        get {
            return weakInteractableViews.compactMap { $0.view }
        }
        set {
            weakInteractableViews = newValue.map { WeakView(view: $0) }
        }
    }
    private var weakInteractableViews: [WeakView] = []

    /// Observes the scene geometry: UIKit rotates the window with the scene, but doesn't resize it.
    var geometryObservation: NSKeyValueObservation?

    convenience init(overlayScene windowScene: UIWindowScene?) {
        if let windowScene = windowScene {
            self.init(windowScene: windowScene)
        } else {
            self.init(frame: .zero)
        }
    }

    override init(windowScene: UIWindowScene) {
        super.init(windowScene: windowScene)
        initialize()
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        initialize()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        initialize()
    }

    override var windowScene: UIWindowScene? {
        didSet {
            observeSceneGeometry()
            update()
        }
    }

    func initialize() {
        backgroundColor = .clear
        // Above the app windows, so the border isn't covered by a window shown later
        windowLevel = UIWindow.Level(rawValue: UIWindow.Level.normal.rawValue + 1)
        border.isUserInteractionEnabled = false
        // Screen corners are continuous curves, not circular arcs
        border.layer.cornerCurve = .continuous
        addSubview(border)
        observeSceneGeometry()
        update()
    }

    func observeSceneGeometry() {
        geometryObservation = nil
        if #available(iOS 16.0, tvOS 16.0, *) {
            geometryObservation = windowScene?.observe(\.effectiveGeometry) { [weak self] _, _ in
                // UIKit updates the scene geometry on the main thread
                MainActor.assumeIsolated {
                    self?.update()
                }
            }
        } else {
            #if os(iOS)
            NotificationCenter.default.removeObserver(self, name: UIDevice.orientationDidChangeNotification, object: nil)
            NotificationCenter.default.addObserver(self, selector: #selector(sceneGeometryMayHaveChanged), name: UIDevice.orientationDidChangeNotification, object: nil)
            #endif
        }
    }

    @objc func sceneGeometryMayHaveChanged() {
        // The scene finishes its rotation after the device orientation notification
        DispatchQueue.main.async { [weak self] in
            self?.update()
        }
    }

    /// Adds or removes the "breathe" animation.
    /// Pausing the whole layer instead would also freeze the show and hide animations.
    func updateBreathing() {
        let hasAnimation = border.layer.animation(forKey: "breathe") != nil
        if isBreathing && !hasAnimation {
            let animation = CAKeyframeAnimation(keyPath: "opacity")
            animation.values = [1, 0.7, 0.5, 1]
            animation.duration = 2
            animation.repeatCount = .greatestFiniteMagnitude
            animation.isRemovedOnCompletion = false
            border.layer.add(animation, forKey: "breathe")
        } else if !isBreathing && hasAnimation {
            border.layer.removeAnimation(forKey: "breathe")
        }
    }

    @objc func update() {
        // Cover the whole scene. UIKit keeps the window in the scene's coordinate space,
        // so it follows interface rotations and resizes on its own.
        let sceneBounds = windowScene?.coordinateSpace.bounds ?? screen.bounds
        if frame != sceneBounds {
            frame = sceneBounds
        }
        layoutBorder()

        border.layer.borderWidth = length * 2
        border.layer.borderColor = color.cgColor

        updateBreathing()
    }

    func layoutBorder() {
        border.frame = bounds.insetBy(dx: -length, dy: -length)
        // The border view overflows the screen by `length`, so its corners must be
        // `length` wider than the screen corners for the border to follow them.
        let screenRadius = cornerRadius ?? automaticCornerRadius
        border.layer.cornerRadius = screenRadius > 0 ? screenRadius + length : 0
    }

    /// An approximation of the screen corner radius. UIKit doesn't expose the real value.
    var automaticCornerRadius: CGFloat {
        #if os(iOS)
        // The device corners only matter when the scene covers the whole screen.
        // Not the case in Split View, Slide Over, or Stage Manager.
        guard coversWholeScreen else {
            return 0
        }
        let insets = safeAreaInsets
        // Devices with rounded screen corners have a home indicator, hence a bottom inset in any orientation
        guard insets.bottom > 0 else {
            return 0
        }
        // The notch, or the dynamic island, follows the orientation
        var radius = max(insets.top, insets.left, insets.right)

        // EXCEPTION for iPhone XR and 11 that have weird corners comparing to the safeArea value
        if radius == 44 && traitCollection.displayScale == 2 && traitCollection.userInterfaceIdiom == .phone {
            radius += 4
        }
        return radius
        #else
        // No round corners on TVs
        return 0
        #endif
    }

    #if os(iOS)
    var coversWholeScreen: Bool {
        guard let windowScene = windowScene else {
            return true
        }
        let size = windowScene.coordinateSpace.bounds.size
        let screenSize = windowScene.screen.bounds.size
        return size == screenSize || size == CGSize(width: screenSize.height, height: screenSize.width)
    }
    #endif

    override func layoutSubviews() {
        super.layoutSubviews()
        layoutBorder()
    }

    override func safeAreaInsetsDidChange() {
        super.safeAreaInsetsDidChange()
        layoutBorder()
    }

    override var isOpaque: Bool {
        get {
            return false
        }
        set {}
    }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        if areInteractionsEnabled {
            return nil
        }
        return interactableView(at: point, with: event) ?? super.hitTest(point, with: event)
    }

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
        if areInteractionsEnabled {
            return false
        }
        return interactableView(at: point, with: event) != nil || super.point(inside: point, with: event)
    }

    /// The view that would receive the event without the overlay, if it belongs to a whitelisted view.
    /// Hit testing the whitelisted view's window, rather than the view itself, accounts for hidden
    /// or non-interactive ancestors, and for views covering the whitelisted one.
    func interactableView(at point: CGPoint, with event: UIEvent?) -> UIView? {
        let views = interactableViews
        var testedWindows: [UIWindow] = []
        for view in views {
            guard let window = view.window, window !== self, !window.isHidden,
                  !testedWindows.contains(where: { $0 === window }) else {
                continue
            }
            testedWindows.append(window)
            guard let hit = window.hitTest(window.convert(point, from: self), with: event) else {
                continue
            }
            if views.contains(where: { hit.isDescendant(of: $0) }) {
                return hit
            }
        }
        return nil
    }
}

/// Holds a view without retaining it
struct WeakView {
    weak var view: UIView?
}
