# ScreenRim

[![](https://img.shields.io/endpoint?url=https%3A%2F%2Fswiftpackageindex.com%2Fapi%2Fpackages%2FDean151%2FScreenRim%2Fbadge%3Ftype%3Dswift-versions)](https://swiftpackageindex.com/Dean151/ScreenRim)
[![](https://img.shields.io/endpoint?url=https%3A%2F%2Fswiftpackageindex.com%2Fapi%2Fpackages%2FDean151%2FScreenRim%2Fbadge%3Ftype%3Dplatforms)](https://swiftpackageindex.com/Dean151/ScreenRim)

![Overlay preview](https://github.com/Dean151/ScreenRim/blob/main/Screenshots/preview.png)

Adds a UIWindow containing a border layer of the color of your choice. Perfect to show an active state, or a recording state.

### Features

- iOS 15 & tvOS 15 compatible
- Works with the UIScene life cycle
- Add a border layer on the screen
- Follows the rounded corners of the screen, including devices with uneven corners like the iPhone Duo
- Follows the corners of the window when it isn't fullscreen, on iOS 26 and later
- Animates in, out and "breathe"
- Supports any borders width & colors
- Allows disabling user interactions (with a whitelist of views that stay interactable)

### Requirements

- iOS ≥ 15 or tvOS ≥ 15
- Xcode ≥ 16

### Installation

Add this repository to your project as a Swift package:

```
.package(url: "https://github.com/Dean151/ScreenRim.git", from: "1.0.0-beta1")
```

### Migrating from RecordingOverlay

The library was previously named RecordingOverlay. Starting with 1.0.0, the package, the product and the module are named ScreenRim:
- Replace `import RecordingOverlay` with `import ScreenRim`, and depend on the `ScreenRim` product
- The `RecordingOverlay` class is now `ScreenRim`. The former name stays available as a deprecated alias, so your code keeps compiling with a warning

### Usage

You can instantiate a basic overlay with a static helper
```
// Show an overlay for 3s
let overlay = ScreenRim.show()
DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
    overlay.hide()
}
```

The overlay is displayed in the active window scene. When your app has several scenes, you can provide the one to use:
```
let overlay = ScreenRim.show(on: view.window?.windowScene)
// or
let overlay = ScreenRim(windowScene: view.window?.windowScene)
```

Or you may want to set things up a bit more:
```
// If you don't need your settings to persist after hiding,
// Store it in a weak variable. The overlay will retain itself while being shown.
weak var overlay: ScreenRim?

func viewDidAppear(_ animated: Bool) {
    super.viewDidAppear(animated)
    
    let overlay = ScreenRim()
    
    // Change the color
    overlay.color = .blue
    
    // And the border size
    overlay.length = 10
    
    // You may also want to disable the default "breathing" animation
    overlay.isBreathing = false
    
    // The border follows the screen corners, or the window ones. When the automatic radius doesn't match, you can set it
    overlay.cornerRadius = 55
    
    // Then show it on the screen
    overlay.show(animated: animated)
    
    // It's shown, so it's autoretaining itself. The weak property will just be a reference.
    self.overlay = overlay
}

func viewDidDisappear(_ animated: Bool) {
    super.viewDidDisappear(animated)
    
    self.overlay?.hide(animated: animated)
    // overlay becomes nil once the hide animation ends, since it's not retained anymore.
    // Use `isVisible` to know whether it's still on screen.
}
```

And you can also disable the user interactions completely, or partly:
```
// Disable user interactions, except for one view
overlay.disableInteractions(exceptFor: myViewInteractable)

// Or multiple views. When called multiple times, only the last list of views will be taken into account
overlay.disableInteractions(exceptFor: [view1, view2])

// Hiding the overlay gives the control back to the user, or you can enable the interactions again.
// The whitelisted views are not retained by the overlay.
overlay.enableInteractions()
```

### An issue?

Don't hesitate to file an issue on Github, and/or contribute by forking and then propose changes via a Pull Request
