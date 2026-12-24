import SwiftUI
import UIKit

/// Luk tastaturet ved tryk uden for et tekstfelt (overalt i appen).
/// Et tryk-greb på vinduet, der ikke stjæler trykket fra knapper og lister.
final class KeyboardDismisser: NSObject, UIGestureRecognizerDelegate {
    static let shared = KeyboardDismisser()
    private weak var installedOn: UIWindow?

    func install() {
        guard let w = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene }).flatMap(\.windows).first(where: \.isKeyWindow),
              w !== installedOn else { return }
        let tap = UITapGestureRecognizer(target: self, action: #selector(tapped))
        tap.cancelsTouchesInView = false
        tap.delegate = self
        w.addGestureRecognizer(tap)
        installedOn = w
    }

    @objc private func tapped(_ g: UITapGestureRecognizer) {
        g.view?.endEditing(true)
    }

    func gestureRecognizer(_ g: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        var v = touch.view
        while let x = v {
            if x is UITextField || x is UITextView { return false }
            v = x.superview
        }
        return true
    }

    func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith o: UIGestureRecognizer) -> Bool { true }
}

extension View {
    /// Træk ned i listen eller tryk "Færdig" over tastaturet for at lukke det.
    /// `bar: false`: siden har selv en "Færdig"-knap.
    func dismissableKeyboard(bar: Bool = true) -> some View {
        self
            .scrollDismissesKeyboard(.interactively)
            .toolbar {
                if bar {
                    ToolbarItemGroup(placement: .keyboard) {
                        Spacer()
                        Button("Færdig") {
                            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                        }
                        .fontWeight(.semibold)
                    }
                }
            }
    }
}
