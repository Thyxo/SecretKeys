// Udløsere til nedtællingen, der ikke er en almindelig SwiftUI-knap: berøring uden at stjæle trykket,
// lydstyrkeknapperne (som i RePhoto) og Action-knappen (en genvej, som iPhonen kører).
import AppIntents
import AVFoundation
import MediaPlayer
import SwiftUI
import UIKit

// MARK: - Berøring

/// Lytter på hele vinduet. Låseskærmens egne greb (stryg op, notifikationer, knapper) virker som før.
struct SecretTouch: UIViewRepresentable {
    let kind: String
    /// Må det her punkt (del af skærmen) starte nedtællingen lige nu?
    let allowed: (CGPoint) -> Bool
    let fire: () -> Void

    func makeUIView(context: Context) -> Host { Host() }

    func updateUIView(_ v: Host, context: Context) {
        v.allowed = allowed
        v.fire = fire
        v.set(kind)
    }

    static func dismantleUIView(_ v: Host, coordinator: ()) { v.remove() }

    final class Host: UIView, UIGestureRecognizerDelegate {
        var allowed: (CGPoint) -> Bool = { _ in false }
        var fire: () -> Void = {}
        private var kind = "none"
        private var greb: UIGestureRecognizer?

        init() {
            super.init(frame: .zero)
            isUserInteractionEnabled = false
        }

        required init?(coder: NSCoder) { fatalError() }

        func set(_ k: String) {
            guard k != kind else { return }
            kind = k
            install()
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            install()
        }

        func remove() {
            if let greb { greb.view?.removeGestureRecognizer(greb) }
            greb = nil
        }

        private func install() {
            remove()
            guard let window, kind != "none" else { return }
            let g: UIGestureRecognizer
            if kind == "hold" {
                let l = UILongPressGestureRecognizer(target: self, action: #selector(hit))
                l.minimumPressDuration = 0.5
                g = l
            } else {
                let t = UITapGestureRecognizer(target: self, action: #selector(hit))
                t.numberOfTapsRequired = kind == "double" ? 2 : kind == "triple" ? 3 : 1
                t.numberOfTouchesRequired = kind == "two" ? 2 : 1
                g = t
            }
            g.cancelsTouchesInView = false
            g.delaysTouchesEnded = false
            g.delegate = self
            window.addGestureRecognizer(g)
            greb = g
        }

        @objc private func hit(_ g: UIGestureRecognizer) {
            if g is UILongPressGestureRecognizer, g.state != .began { return }
            fire()
        }

        func gestureRecognizer(_ g: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            guard let w = window, w.bounds.width > 0 else { return false }
            let p = touch.location(in: w)
            return allowed(CGPoint(x: p.x / w.bounds.width, y: p.y / w.bounds.height))
        }

        func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith o: UIGestureRecognizer) -> Bool { true }
    }
}

// MARK: - Lydstyrkeknapperne

/// Mens Perform kører: et tryk melder sig her, og lydstyrken sættes tilbage. En skjult lydskyder holder iOS' boble væk.
@MainActor
final class VolumeKeys {
    private var watch: NSKeyValueObservation?
    private lazy var view = MPVolumeView(frame: CGRect(x: -2000, y: -2000, width: 10, height: 10))
    private var level: Float = 0.5, last: Float = 0.5, before: Float = 0.5
    private var kind = "none"
    private var fire: () -> Void = {}

    func start(_ kind: String, _ fire: @escaping () -> Void) {
        stop()
        guard kind != "none" else { return }
        self.kind = kind
        self.fire = fire
        let session = AVAudioSession.sharedInstance()
        // Musik spiller videre
        try? session.setCategory(.ambient, options: [.mixWithOthers])
        try? session.setActive(true)
        before = session.outputVolume
        // Helt i bund eller i top kan den ene knap ikke mærkes
        level = min(0.9, max(0.1, before))
        last = before
        attach()
        if level != before { put(level) }
        watch = session.observe(\.outputVolume, options: [.new]) { [weak self] _, c in
            guard let v = c.newValue else { return }
            Task { @MainActor in self?.changed(v) }
        }
    }

    func stop() {
        guard watch != nil else { return }
        watch = nil
        put(before)
        let v = view
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in if self?.watch == nil { v.removeFromSuperview() } }
    }

    /// Appen er fremme igen: iOS kan have slået lyden fra i mellemtiden
    func resume() {
        guard watch != nil else { return }
        try? AVAudioSession.sharedInstance().setActive(true)
        attach()
        last = AVAudioSession.sharedInstance().outputVolume
        put(level)
    }

    private func attach() {
        guard view.superview == nil,
              let w = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first else { return }
        view.alpha = 0.01
        w.addSubview(view)
    }

    private func changed(_ v: Float) {
        guard watch != nil else { return }
        let down = v < last
        last = v
        // Vores egen tilbagestilling
        if abs(v - level) < 0.01 { return }
        put(level)
        guard UIApplication.shared.applicationState == .active else { return }
        if kind == "both" || kind == (down ? "down" : "up") { fire() }
    }

    private func put(_ v: Float) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) { [view] in
            view.subviews.compactMap { $0 as? UISlider }.first?.value = v
        }
    }
}

// MARK: - Action-knappen

/// Genvejen "Nedtælling". Gør kun noget, mens Perform er åben på skærmen.
struct CountdownIntent: AppIntent {
    static let title: LocalizedStringResource = "Nedtælling"
    static let description = IntentDescription("Uret på den falske låseskærm tæller hen til den rigtige tid. Virker kun, mens Perform er åben.")
    static let openAppWhenRun = false

    @MainActor
    func perform() async throws -> some IntentResult {
        let lock = AppModel.shared.lock
        if UIApplication.shared.applicationState != .background, lock.s.clock.rollAction { lock.rollBack() }
        return .result()
    }
}

struct SecretKeysShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: CountdownIntent(), phrases: ["Nedtælling i \(.applicationName)"], shortTitle: "Nedtælling", systemImageName: "clock.arrow.2.circlepath")
    }
}
