import SwiftUI
import UIKit

/// Reads the remote on the player, where nothing else can take the focus.
///
/// A press on the ring does something; a touch or a swipe only wakes the screen. Back is only read while `takesBack` says so:
/// the player is the top of needle, so there it leads to the Home Screen, as the system wants.
struct RemoteKeys: UIViewRepresentable {
    enum Key { case left, right, up, down, centre, playPause, back }
    /// Down, held for a moment, and let go. `short` is false if the key was held before.
    enum Event { case down(Key), held(Key), up(Key, short: Bool), touch }
    var takesBack: () -> Bool
    var act: (Event) -> Void

    func makeUIView(context: Context) -> Catcher { let v = Catcher(); v.act = act; v.takesBack = takesBack; return v }
    func updateUIView(_ v: Catcher, context: Context) { v.act = act; v.takesBack = takesBack }

    final class Catcher: UIView {
        var act: (Event) -> Void = { _ in }
        var takesBack: () -> Bool = { false }
        private var pressed: (key: Key, timer: Task<Void, Never>, isHeld: Bool)?
        override var canBecomeFocused: Bool { true }
        /// needle opens on an empty page. If nothing there could take the focus, the system doesn't look again by itself,
        /// and the first press would get lost.
        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard window != nil else { return }
            Task { [weak self] in guard let self, window != nil else { return }; UIFocusSystem.focusSystem(for: self)?.requestFocusUpdate(to: self) }
        }
        /// Only silences the system's ring around it.
        override func didUpdateFocus(in context: UIFocusUpdateContext, with coordinator: UIFocusAnimationCoordinator) {}

        private func key(_ t: UIPress.PressType) -> Key? {
            switch t { case .leftArrow: .left; case .rightArrow: .right; case .upArrow: .up; case .downArrow: .down; case .select: .centre; case .playPause: .playPause; case .menu: .back; default: nil }
        }
        override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
            guard let k = presses.lazy.compactMap({ self.key($0.type) }).first, k != .back || takesBack() else { return super.pressesBegan(presses, with: event) }
            pressed?.timer.cancel()
            pressed = (k, Task { [weak self] in
                try? await Task.sleep(for: .seconds(0.45))
                guard !Task.isCancelled, let self, self.pressed?.key == k else { return }
                self.pressed?.isHeld = true; self.act(.held(k))
            }, false)
            act(.down(k))
        }
        override func pressesEnded(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
            guard let k = presses.lazy.compactMap({ self.key($0.type) }).first, k != .back || pressed?.key == .back else { return super.pressesEnded(presses, with: event) }
            guard let p = pressed, p.key == k else { return }
            p.timer.cancel(); pressed = nil; act(.up(k, short: !p.isHeld))
        }
        override func pressesCancelled(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
            guard let p = pressed else { return super.pressesCancelled(presses, with: event) }
            p.timer.cancel(); pressed = nil; act(.up(p.key, short: false))
        }
        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) { act(.touch); super.touchesBegan(touches, with: event) }
        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) { act(.touch); super.touchesMoved(touches, with: event) }
    }
}
