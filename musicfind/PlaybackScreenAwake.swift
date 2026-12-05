import SwiftUI
import UIKit

/// Observe touches on the window, including presented sheets, without consuming gestures.
struct PlaybackScreenAwake: UIViewRepresentable {
    enum Mode { case inactive, playing, idle }
    let mode: Mode

    func makeUIView(context: Context) -> Monitor { Monitor() }

    func updateUIView(_ view: Monitor, context: Context) {
        view.mode = mode
    }

    static func dismantleUIView(_ view: Monitor, coordinator: ()) {
        view.mode = .inactive
    }

    final class Monitor: UIView {
        private static let activeMonitors = NSHashTable<Monitor>.weakObjects()
        private var expiration: Timer?
        private var deadline: TimeInterval = 0
        private lazy var observer = TouchObserver(target: nil, action: nil)
        private static let idleGrace: TimeInterval = 120
        var mode: Mode = .inactive {
            didSet { if mode != oldValue { configure() } }
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            configure()
        }

        private func configure() {
            observer.view?.removeGestureRecognizer(observer)
            expiration?.invalidate()
            expiration = nil
            Self.activeMonitors.remove(self)
            if mode == .playing, window != nil {
                Self.activeMonitors.add(self)
            } else if mode == .idle, let window {
                observer.activity = { [weak self] in self?.extend() }
                observer.cancelsTouchesInView = false
                observer.delaysTouchesBegan = false
                observer.delaysTouchesEnded = false
                window.addGestureRecognizer(observer)
                extend()
            }
            Self.updateSystemTimer()
        }

        private func extend() {
            deadline = ProcessInfo.processInfo.systemUptime + Self.idleGrace
            guard expiration == nil else { return }
            Self.activeMonitors.add(self)
            Self.updateSystemTimer()
            schedule(after: Self.idleGrace)
        }

        private func schedule(after interval: TimeInterval) {
            let timer = Timer(timeInterval: interval, repeats: false) { [weak self] _ in
                MainActor.assumeIsolated { self?.checkDeadline() }
            }
            expiration = timer
            RunLoop.main.add(timer, forMode: .common)
        }

        private func checkDeadline() {
            let remaining = deadline - ProcessInfo.processInfo.systemUptime
            if remaining > 0 {
                schedule(after: remaining)
            } else {
                expiration = nil
                Self.activeMonitors.remove(self)
                Self.updateSystemTimer()
            }
        }

        private static func updateSystemTimer() {
            UIApplication.shared.isIdleTimerDisabled = !activeMonitors.allObjects.isEmpty
        }
    }

    private final class TouchObserver: UIGestureRecognizer {
        var activity: (() -> Void)?
        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) { activity?() }
        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) { activity?() }
        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
            activity?()
            state = .failed
        }
        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) { state = .failed }
        override func canPrevent(_ other: UIGestureRecognizer) -> Bool { false }
        override func canBePrevented(by other: UIGestureRecognizer) -> Bool { false }
    }
}
