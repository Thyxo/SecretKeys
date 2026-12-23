// Notifikationerne på låseskærmen: kort, stak, antal og Notifikationscenter.
// Alle mål er taget på ægte iOS 26-screenshots (393 × 852 pt) og skaleres til skærmen.
import SwiftUI
import UIKit

enum NoteLayout {
    static let space = "lock"
    /// Kortene står 14,7 pt fra kanten, med 8,7 pt imellem, og ender 723 pt nede
    static let side = 14.7, gap = 8.7, bottom = 723.0, radius = 23.5
    /// Højst så høj er listen, før den ruller (under det lave ur)
    static let most = 480.0

    /// Et korts højde, regnet ud fra teksten (til valget mellem højt og lavt ur)
    static func height(_ n: ShownNote) -> Double {
        let body = UIFont.systemFont(ofSize: 15)
        let w = 266.0 - (n.note.thumb.isEmpty ? 0 : 44)
        let r = (n.text as NSString).boundingRect(with: CGSize(width: w, height: 1000), options: [.usesLineFragmentOrigin], attributes: [.font: body], context: nil)
        let lines = n.text.isEmpty ? 0 : max(1, min(4, Int((r.height / body.lineHeight).rounded())))
        return max(66, 11.5 + 18 + (n.subtitle.isEmpty ? 0 : 20) + (n.note.urgent ? 18 : 0) + 22 * Double(lines) + 14.6) + Double(min(2, max(0, n.note.count - 1))) * 8
    }

    /// Er der ikke plads mellem uret og knapperne, bliver uret lavt, som på iPhone
    static func needsRoom(_ notes: [ShownNote], _ s: LockSettings) -> Bool {
        guard !notes.isEmpty else { return false }
        let h = s.noteStyle == "stack" ? height(notes[0]) + 16 : notes.reduce(-gap) { $0 + height($1) + gap }
        return LockClock.top + s.clockY + s.clockSize + 12 + h > bottom
    }
}

// MARK: - Ikonet

/// Et app-ikon: tegnet, fra hjemmeskærmen eller eget billede
struct NoteIcon: View {
    @ObservedObject var lock: LockModel
    let icon: String
    let d: CGFloat

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: d * 0.235, style: .continuous)
        Group {
            if let app = NoteApp.by(icon) {
                LinearGradient(colors: [Color(hex: app.top), Color(hex: app.bottom)], startPoint: .top, endPoint: .bottom)
                    .overlay {
                        Image(systemName: app.symbol).resizable().scaledToFit()
                            .foregroundStyle(Color(hex: app.ink))
                            .frame(width: d * 0.6, height: d * 0.56)
                    }
            } else if let img = lock.noteImage(icon) {
                Image(uiImage: img).resizable().scaledToFill()
            } else {
                Color(white: 0.3).overlay { Image(systemName: "app.dashed").foregroundStyle(.white.opacity(0.7)) }
            }
        }
        .frame(width: d, height: d)
        .clipShape(shape)
        .overlay { shape.strokeBorder(.white.opacity(0.18), lineWidth: d * 0.018) }
    }
}

// MARK: - Glasset

/// Kortets glas: baggrunden sløret 3,4 pt og lysnet 7,5 %, med en 1 pt lys kant. `cut` = kun strimlen under kortet foran.
struct NoteGlass: View {
    @ObservedObject var lock: LockModel
    let screen: CGSize
    var shade = 1.0
    var open = 0.0
    var cut: CGFloat = 0

    var body: some View {
        let k = screen.width / 393
        GeometryReader { g in
            let f = g.frame(in: .named(NoteLayout.space))
            let shape = StripShape(radius: NoteLayout.radius * k, cut: cut)
            ZStack(alignment: .topLeading) {
                LockWallpaper(image: lock.noteBackdrop, s: lock.s, size: screen)
                    .overlay(Color.black.opacity(lock.s.dim))
                    .overlay { NoteShade(size: screen).opacity(shade * (1 - open)) }
                    .overlay(Color.black.opacity(0.5 * open))
                    .overlay(Color.white.opacity(0.075).blendMode(.plusLighter))
                    .offset(x: -f.minX, y: -f.minY)
            }
            .frame(width: g.size.width, height: g.size.height, alignment: .topLeading)
            .clipShape(shape)
            .overlay {
                RoundedRectangle(cornerRadius: NoteLayout.radius * k, style: .continuous)
                    .strokeBorder(LinearGradient(colors: [.white.opacity(0.32), .white.opacity(0.24), .white.opacity(0.32)], startPoint: .topLeading, endPoint: .bottomTrailing),
                                  lineWidth: 1 * k)
                    .clipShape(shape)
            }
        }
        .allowsHitTesting(false)
    }
}

/// Kortets form. Med `cut` er kun det nederste stykke tilbage, som stikker frem under kortet foran.
private struct StripShape: Shape {
    let radius: CGFloat
    let cut: CGFloat

    func path(in r: CGRect) -> Path {
        let all = RoundedRectangle(cornerRadius: radius, style: .continuous).path(in: r)
        guard cut > 0 else { return all }
        // Kortet foran er lidt bredere og ender `cut` højere oppe
        let front = RoundedRectangle(cornerRadius: radius, style: .continuous).path(in: CGRect(x: r.minX - 14, y: r.minY - 200, width: r.width + 28, height: r.height + 200 - cut))
        return all.subtracting(front)
    }
}

// MARK: - Kortet

struct NoteCard: View {
    @ObservedObject var lock: LockModel
    let n: ShownNote
    let screen: CGSize
    var shade = 1.0
    var open = 0.0
    /// Kort bagved (stak): flere fra samme app eller hele bunken
    var behind: Int?
    /// Banner oven på hjemmeskærmen: glasset ser det, der ligger under
    var banner = false

    var body: some View {
        let k = screen.width / 393
        let layers = banner ? 0 : min(2, max(0, behind ?? n.note.count - 1))
        VStack(spacing: 0) {
            content(k)
                .background {
                    if banner {
                        RoundedRectangle(cornerRadius: NoteLayout.radius * k, style: .continuous).fill(.ultraThinMaterial)
                            .overlay { RoundedRectangle(cornerRadius: NoteLayout.radius * k, style: .continuous).strokeBorder(.white.opacity(0.22), lineWidth: 1 * k) }
                    } else {
                        NoteGlass(lock: lock, screen: screen, shade: shade, open: open)
                    }
                }
            ForEach(0..<layers, id: \.self) { i in
                Color.clear
                    .frame(height: 8 * k)
                    .overlay(alignment: .bottom) {
                        NoteGlass(lock: lock, screen: screen, shade: shade, open: open, cut: 8 * k)
                            .frame(height: 60 * k)
                            .padding(.horizontal, (i == 0 ? 14 : 24) * k)
                    }
            }
        }
        .frame(width: (393 - 2 * NoteLayout.side) * k)
    }

    private func content(_ k: CGFloat) -> some View {
        HStack(alignment: .center, spacing: 12.3 * k) {
            icon(k)
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline, spacing: 6 * k) {
                    if n.note.urgent {
                        VStack(alignment: .leading, spacing: 0) {
                            Text("TIDSFØLSOM").font(.system(size: 13 * k)).foregroundStyle(.white.opacity(0.6))
                            Text(n.title).font(.system(size: 15 * k, weight: .semibold))
                        }
                        .lineLimit(1)
                    } else {
                        title(k)
                    }
                    Spacer(minLength: 0)
                    time(k)
                }
                VStack(alignment: .leading, spacing: 0) {
                    if !n.subtitle.isEmpty {
                        Text(n.subtitle).font(.system(size: 15 * k, weight: .semibold)).lineLimit(1).padding(.top, 2.1 * k)
                    }
                    if !n.text.isEmpty {
                        Text(n.text).font(.system(size: 15 * k)).lineSpacing(4.1 * k).lineLimit(4)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 4.1 * k)
                    }
                }
                .padding(.trailing, (n.note.thumb.isEmpty ? 0 : 44) * k)
            }
            .overlay(alignment: .topTrailing) {
                if let t = lock.noteImage(n.note.thumb) {
                    Image(uiImage: t).resizable().scaledToFill()
                        .frame(width: 32 * k, height: 32 * k)
                        .clipShape(RoundedRectangle(cornerRadius: 6 * k, style: .continuous))
                        .padding(.top, 25 * k)
                }
            }
        }
        .foregroundStyle(.white.opacity(0.91))
        .padding(.leading, 13.7 * k)
        .padding(.trailing, 17.6 * k)
        .padding(.top, 11.5 * k)
        .padding(.bottom, 14.6 * k)
        .frame(maxWidth: .infinity, minHeight: 66 * k, alignment: .leading)
        .contentShape(Rectangle())
    }

    private func title(_ k: CGFloat) -> some View {
        Text(n.title).font(.system(size: 15 * k, weight: .semibold)).lineLimit(1)
    }

    private func time(_ k: CGFloat) -> some View {
        Text(n.time).font(.system(size: 13.5 * k)).foregroundStyle(.white.opacity(0.62)).lineLimit(1).layoutPriority(1)
    }

    /// Sort tal, når der er flere fra samme app
    @ViewBuilder private func number(_ k: CGFloat) -> some View {
        if n.note.count > 1 {
            Text("\(n.note.count)")
                .font(.system(size: 13 * k, weight: .semibold)).foregroundStyle(.white)
                .padding(.horizontal, 5 * k)
                .frame(minWidth: 18 * k, minHeight: 18 * k)
                .background(Capsule().fill(.black))
                .fixedSize()
                .offset(x: 4.3 * k, y: -4 * k)
        }
    }

    @ViewBuilder private func icon(_ k: CGFloat) -> some View {
        if let a = lock.noteImage(n.note.avatar) {
            Image(uiImage: a).resizable().scaledToFill()
                .frame(width: 38 * k, height: 38 * k)
                .clipShape(Circle())
                .overlay(alignment: .bottomTrailing) { NoteIcon(lock: lock, icon: n.note.icon, d: 15.7 * k).offset(x: 3 * k, y: 3 * k) }
                .overlay(alignment: .topTrailing) { number(k) }
        } else {
            NoteIcon(lock: lock, icon: n.note.icon, d: 38 * k)
                .overlay(alignment: .topTrailing) { number(k) }
        }
    }
}

// MARK: - På låseskærmen

/// Kortene nederst på låseskærmen. `stacked` = én bunke med den nyeste øverst.
struct NoteStack: View {
    @ObservedObject var lock: LockModel
    let notes: [ShownNote]
    let size: CGSize
    var stacked = false
    /// Hvor kortene ender (editoren skal have plads til sine knapper)
    var bottom = NoteLayout.bottom

    var body: some View {
        let k = size.width / 393, sy = size.height / 852
        let tall = notes.reduce(-NoteLayout.gap) { $0 + NoteLayout.height($1) + NoteLayout.gap } > NoteLayout.most
        Group {
            if stacked, let first = notes.first {
                NoteCard(lock: lock, n: first, screen: size, behind: notes.count > 1 ? notes.count - 1 : nil)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            } else if tall {
                ScrollView(showsIndicators: false) { list(k) }.frame(height: NoteLayout.most * k)
            } else {
                list(k)
            }
        }
        .frame(width: size.width, height: bottom * sy, alignment: .bottom)
        .frame(width: size.width, height: size.height, alignment: .top)
    }

    private func list(_ k: CGFloat) -> some View {
        VStack(spacing: NoteLayout.gap * k) {
            ForEach(notes) { n in
                NoteCard(lock: lock, n: n, screen: size)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
    }
}

// MARK: - Notifikationscenter

struct NoteCenter: View {
    @ObservedObject var lock: LockModel
    let notes: [ShownNote]
    let size: CGSize
    let close: () -> Void
    @State private var closing = false

    var body: some View {
        let k = size.width / 393, sy = size.height / 852
        let front = notes.filter { !$0.note.old }, old = notes.filter(\.note.old)
        ScrollView(showsIndicators: false) {
            VStack(spacing: NoteLayout.gap * k) {
                ForEach(front) { card($0, sy) }
                HStack {
                    Text("Notifikationscenter").font(.system(size: 28 * k)).lineLimit(1)
                    Spacer()
                    Button(action: close) {
                        Image(systemName: "xmark").font(.system(size: 14 * k, weight: .semibold))
                            .frame(width: 34 * k, height: 34 * k)
                            .background(Circle().fill(.white.opacity(0.08)))
                            .overlay { Circle().strokeBorder(.white.opacity(0.28), lineWidth: 1 * k) }
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                }
                .foregroundStyle(.white)
                .padding(.leading, 25 * k).padding(.trailing, 13.5 * k)
                .padding(.top, front.isEmpty ? 0 : 10 * k)
                ForEach(old) { card($0, sy) }
            }
            .padding(.top, 10 * k)
            .padding(.bottom, 40 * k)
        }
        // Træk ned fra toppen = luk, som på iPhone
        .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y < -70 } action: { _, far in
            if far, !closing { closing = true; close() }
        }
        .frame(width: size.width, height: (738 - 228) * sy)
        .clipped()
        .position(x: size.width / 2, y: (228 + 738) / 2 * sy)
        .frame(width: size.width, height: size.height)
    }

    /// Kortene forneden glider ind under dem over, når der er flere, end der er plads til
    private func card(_ n: ShownNote, _ sy: CGFloat) -> some View {
        let limit = NoteLayout.bottom * sy
        return NoteCard(lock: lock, n: n, screen: size, shade: 0, open: 1)
            .visualEffect { c, g in
                let over = max(0, g.frame(in: .named(NoteLayout.space)).maxY - limit), t = min(1, over / 160)
                return c.scaleEffect(1 - 0.14 * t, anchor: .bottom).offset(y: -over * 0.8).opacity(over > 160 ? max(0, 1 - (over - 160) / 60) : 1)
            }
            .zIndex(-n.at)
    }
}
