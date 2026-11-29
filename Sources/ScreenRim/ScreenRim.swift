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
public final class ScreenRim {

    var autoRetainer: ScreenRim?
    let overlay: ScreenRimWindow
    weak var previousKeyWindow: UIWindow?

    /// True while the hide animation runs. The overlay is still visible during that time.
    var isHiding = false

    /// Identifies the latest hide animation, so the completion of an interrupted one is ignored.
    var hideGeneration = 0

    /// Initialize an overlay for the provided window scene
    /// - Parameter windowScene: The scene the overlay is displayed in.
    ///   When nil, the overlay attaches to the active window scene when it is shown.
    public init(windowScene: UIWindowScene? = nil) {
        self.overlay = ScreenRimWindow(overlayScene: windowScene)
    }

    /// Will initialize and show the overlay
    /// - Parameter windowScene: The scene the overlay is displayed in.
    ///   When nil, the overlay attaches to the active window scene.
    /// - Parameter animated: Should the overlay appear with an animation?
    @discardableResult
    public static func show(on windowScene: UIWindowScene? = nil, animated: Bool = true) -> ScreenRim {
        return ScreenRim(windowScene: windowScene).show(animated: animated)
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
    public func show(animated: Bool = true) -> ScreenRim {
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

    /// The corner radius of the screen, or of the window, that the border follows.
    /// When nil, it's automatic. On iOS 26 and later, UIKit provides the radius of each corner of the window,
    /// that matches the screen corners when fullscreen, and the window corners otherwise.
    /// Before iOS 26, it's looked up from the screen of the device when the scene covers the whole screen, and is 0 otherwise.
    /// Set it if the automatic value doesn't match the device screen. It then applies to every corner.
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

/// The former name of ScreenRim
@available(*, deprecated, renamed: "ScreenRim")
public typealias RecordingOverlay = ScreenRim

// MARK: Private helpers

extension ScreenRim {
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
            overlay.windowScene = ScreenRim.activeWindowScene()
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

final class ScreenRimWindow: UIWindow {

    /// The view drawing the border. It overflows the window by `length` on every side,
    /// so only half of its border is visible on screen.
    let border = UIView()

    /// An invisible view covering the window, whose corners are concentric with the window ones.
    /// UIKit gives it the radius of each window corner, starting with iOS 26.
    let cornersProbe = UIView()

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
        cornersProbe.isUserInteractionEnabled = false
        if #available(iOS 26.0, tvOS 26.0, *) {
            cornersProbe.cornerConfiguration = .corners(radius: .containerConcentric())
        }
        addSubview(cornersProbe)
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
        cornersProbe.frame = bounds
        border.frame = bounds.insetBy(dx: -length, dy: -length)
        // The border view overflows the window by `length`, so its corners must be
        // `length` wider than the window corners for the border to follow them.
        let radii = cornerRadius.map { CornerRadii(uniform: $0) } ?? automaticCornerRadii
        let borderRadii = radii.map { $0 > 0 ? $0 + length : 0 }
        if #available(iOS 26.0, tvOS 26.0, *) {
            // Some screens, like the iPhone Duo one, have corners of different radii
            border.cornerConfiguration = .corners(
                topLeftRadius: .fixed(borderRadii.topLeft),
                topRightRadius: .fixed(borderRadii.topRight),
                bottomLeftRadius: .fixed(borderRadii.bottomLeft),
                bottomRightRadius: .fixed(borderRadii.bottomRight)
            )
        } else {
            border.layer.cornerRadius = borderRadii.maximum
        }
    }

    /// The radius of each corner of the window
    var automaticCornerRadii: CornerRadii {
        if #available(iOS 26.0, tvOS 26.0, *) {
            // UIKit knows the window corners, whether the window is fullscreen or not.
            // Called from `layoutSubviews`, UIKit lays the window out again when they change.
            return CornerRadii(
                topLeft: cornersProbe.effectiveRadius(corner: .topLeft),
                topRight: cornersProbe.effectiveRadius(corner: .topRight),
                bottomLeft: cornersProbe.effectiveRadius(corner: .bottomLeft),
                bottomRight: cornersProbe.effectiveRadius(corner: .bottomRight)
            )
        }
        return CornerRadii(uniform: legacyCornerRadius)
    }

    /// The screen corner radius before iOS 26, where UIKit doesn't expose it
    var legacyCornerRadius: CGFloat {
        #if os(iOS)
        // The window corners are unknown when the scene doesn't cover the whole screen.
        // Like in Split View, Slide Over, or Stage Manager.
        guard let screen = windowScene?.screen, coversWholeScreen else {
            return 0
        }
        // Devices with rounded screen corners have a home indicator, hence a bottom inset in any orientation
        guard safeAreaInsets.bottom > 0 else {
            return 0
        }
        return ScreenCorners.radius(nativeSize: screen.nativeBounds.size, modelIdentifier: ScreenCorners.modelIdentifier)
            ?? ScreenCorners.estimatedRadius(safeAreaInsets: safeAreaInsets)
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

/// The radius of each corner of a rectangle
struct CornerRadii: Equatable {
    var topLeft: CGFloat
    var topRight: CGFloat
    var bottomLeft: CGFloat
    var bottomRight: CGFloat

    init(topLeft: CGFloat, topRight: CGFloat, bottomLeft: CGFloat, bottomRight: CGFloat) {
        self.topLeft = topLeft
        self.topRight = topRight
        self.bottomLeft = bottomLeft
        self.bottomRight = bottomRight
    }

    init(uniform radius: CGFloat) {
        self.init(topLeft: radius, topRight: radius, bottomLeft: radius, bottomRight: radius)
    }

    var maximum: CGFloat {
        return max(topLeft, topRight, bottomLeft, bottomRight)
    }

    func map(_ transform: (CGFloat) -> CGFloat) -> CornerRadii {
        return CornerRadii(topLeft: transform(topLeft), topRight: transform(topRight), bottomLeft: transform(bottomLeft), bottomRight: transform(bottomRight))
    }
}

/// The screen corner radii of the devices running iOS 15 to 25, where UIKit doesn't expose them.
/// Starting with iOS 26, UIKit provides them, including for newer devices.
enum ScreenCorners {

    /// Radii in points, keyed by the native screen size in pixels, in portrait
    static let radii: [(nativeSize: CGSize, radius: CGFloat)] = [
        // iPhone X, Xs, 11 Pro
        (CGSize(width: 1125, height: 2436), 39),
        // iPhone Xs Max, 11 Pro Max
        (CGSize(width: 1242, height: 2688), 39),
        // iPhone Xʀ, 11
        (CGSize(width: 828, height: 1792), 41.5),
        // iPhone 12 mini, 13 mini
        (CGSize(width: 1080, height: 2340), 44),
        // iPhone 12, 12 Pro, 13, 13 Pro, 14, 16e
        (CGSize(width: 1170, height: 2532), 47.33),
        // iPhone 12 Pro Max, 13 Pro Max, 14 Plus
        (CGSize(width: 1284, height: 2778), 53.33),
        // iPhone 14 Pro, 15, 15 Pro, 16
        (CGSize(width: 1179, height: 2556), 55),
        // iPhone 14 Pro Max, 15 Plus, 15 Pro Max, 16 Plus
        (CGSize(width: 1290, height: 2796), 55),
        // iPhone 16 Pro, 17, 17 Pro
        (CGSize(width: 1206, height: 2622), 62),
        // iPhone 16 Pro Max, 17 Pro Max
        (CGSize(width: 1320, height: 2868), 62),
        // iPhone Air
        (CGSize(width: 1260, height: 2736), 62),
        // iPad Pro 11-inch (1st to 4th generation)
        (CGSize(width: 1668, height: 2388), 18),
        // iPad Pro 12.9-inch (3rd to 6th generation), iPad Air 13-inch
        (CGSize(width: 2048, height: 2732), 18),
        // iPad Air (4th and 5th generation), iPad Air 11-inch. See `largeCornersPads` for the other ones.
        (CGSize(width: 1640, height: 2360), 18),
        // iPad mini (6th generation), iPad mini (A17 Pro)
        (CGSize(width: 1488, height: 2266), 21.5),
        // iPad Pro 11-inch (M4 and later)
        (CGSize(width: 1668, height: 2420), 30),
        // iPad Pro 13-inch (M4 and later)
        (CGSize(width: 2064, height: 2752), 30),
    ]

    /// iPad (10th generation) and iPad (A16) share the iPad Air screen size, with larger corners
    static let largeCornersPads: Set<String> = ["iPad13,18", "iPad13,19", "iPad15,7", "iPad15,8"]

    /// The screen corner radius of the device, if it's a known one
    static func radius(nativeSize: CGSize, modelIdentifier: String?) -> CGFloat? {
        let portraitSize = CGSize(width: min(nativeSize.width, nativeSize.height), height: max(nativeSize.width, nativeSize.height))
        if portraitSize == CGSize(width: 1640, height: 2360), let model = modelIdentifier, largeCornersPads.contains(model) {
            return 25
        }
        return radii.first { $0.nativeSize == portraitSize }?.radius
    }

    /// A rough estimate for unknown devices: the notch, or the dynamic island, roughly matches the corners
    static func estimatedRadius(safeAreaInsets insets: UIEdgeInsets) -> CGFloat {
        return max(insets.top, insets.left, insets.right)
    }

    /// The model identifier of the device, like "iPhone17,1"
    static var modelIdentifier: String? {
        if let simulated = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"] {
            return simulated
        }
        var systemInfo = utsname()
        uname(&systemInfo)
        return withUnsafeBytes(of: &systemInfo.machine) { buffer in
            String(decoding: buffer.prefix { $0 != 0 }, as: UTF8.self)
        }
    }
}
