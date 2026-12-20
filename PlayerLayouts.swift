import SwiftUI
import AppKit
import CoreImage

// The pieces of the Studio and Cinematic players (the layouts themselves are in NotchView, beside the
// classic one, since they share its buttons). Geometry and numbers are in PlayerLayoutModel.swift.

extension PlayerLayout {
    var title: String { L("layout." + rawValue) }
    var hint: String { L("layoutHint." + rawValue) }
}

/// What the player shows: the real song, or the made-up one the Settings preview plays when nothing is.
struct PlayerTrack {
    var title: String
    var artist: String
    var artwork: NSImage?
    var accent: Color
    var duration: Double
    var playing: Bool
    var demo = false
    var key: String { title + "\n" + artist }

    static func demo(accent: Color?) -> PlayerTrack {
        PlayerTrack(title: DemoTrack.title, artist: DemoTrack.artist, artwork: nil,
                    accent: accent ?? Color(red: 0.98, green: 0.56, blue: 0.25), duration: DemoTrack.duration, playing: true, demo: true)
    }
}

private var reduceMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

/// Shuffle or repeat that is on: the accent color and a dot under it, so it isn't told by color alone.
struct ActiveDot: ViewModifier {
    var on: Bool
    var color: Color
    func body(content: Content) -> some View {
        content.overlay(alignment: .bottom) {
            Circle().fill(color).frame(width: 3.5, height: 3.5).offset(y: -2)
                .opacity(on ? 1 : 0)
                .accessibilityHidden(true)
        }
    }
}

// MARK: - Studio

/// Studio's cover: big, softly lit in its own color, sitting back a little while paused.
struct StudioCover: View {
    var image: NSImage?
    var size: CGFloat
    var accent: Color
    var playing: Bool
    var lifted: Bool
    @StateObject private var hover = Box(false)

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        ZStack {
            // No cover: the song's color on graphite, never an empty gray box.
            LinearGradient(colors: [accent.opacity(0.55), NotchInk.ember], startPoint: .topLeading, endPoint: .bottomTrailing)
                .overlay(Image(systemName: "music.note").font(.system(size: size * 0.3, weight: .semibold)).foregroundColor(.white.opacity(0.55)))
            if let image {
                Image(nsImage: image).resizable().interpolation(.high).aspectRatio(contentMode: .fill)
                    .transition(.opacity)
                    .id(ObjectIdentifier(image))
            }
        }
        .frame(width: size, height: size)
        .clipShape(shape)
        .overlay(shape.strokeBorder(Color.white.opacity(0.1), lineWidth: 0.5))
        .shadow(color: accent.opacity(playing ? 0.42 : 0.2), radius: playing ? 16 : 9, y: 4)
        .scaleEffect(reduceMotion ? 1 : (lifted && !playing ? 0.95 : 1) * (hover.value ? 1.02 : 1))
        .opacity(reduceMotion && !playing ? 0.85 : 1)
        .onHover { hover.value = $0 }
        .animation(NotchMoves.pop, value: playing)
        .animation(NotchMoves.touch, value: hover.value)
        .animation(.easeInOut(duration: 0.3), value: image.map(ObjectIdentifier.init))
    }
}

/// Studio's progress: thin bars, the played part in the song's color. Click or drag to go anywhere;
/// pointing shows where a click would land. To VoiceOver it is one slider, not seventy bars.
struct StudioWave: View {
    var track: String
    var fraction: Double
    var position: Double
    var duration: Double
    var accent: Color
    var enabled: Bool
    var onSeek: (Double) -> Void
    @StateObject private var drag = Box<Double?>(nil)
    @StateObject private var pointer = Box<Double?>(nil)

    var body: some View {
        let shown = drag.value ?? fraction
        let preview = drag.value ?? pointer.value
        VStack(spacing: 3) {
            GeometryReader { g in
                let n = WaveBars.count(for: g.size.width)
                let heights = WaveBars.heights(for: track, count: n)
                Canvas { ctx, size in
                    let step = size.width / CGFloat(n)
                    let w = min(WaveBars.bar, step * 0.56)
                    var bars = Path()
                    for i in 0..<n {
                        let h = max(3, heights[i] * size.height)
                        let r = CGRect(x: step * (CGFloat(i) + 0.5) - w / 2, y: (size.height - h) / 2, width: w, height: h)
                        bars.addRoundedRect(in: r, cornerSize: CGSize(width: w / 2, height: w / 2))
                    }
                    ctx.fill(bars, with: .color(.white.opacity(0.22)))
                    // The played part fills continuously, cutting through a bar rather than jumping bar by bar.
                    var played = ctx
                    played.clip(to: Path(CGRect(x: 0, y: 0, width: size.width * shown, height: size.height)))
                    played.fill(bars, with: .color(accent))
                    if let p = pointer.value, drag.value == nil {
                        ctx.fill(Path(roundedRect: CGRect(x: size.width * p - 0.75, y: 0, width: 1.5, height: size.height), cornerRadius: 0.75),
                                 with: .color(.white.opacity(0.75)))
                    }
                }
                .contentShape(Rectangle())
                .onContinuousHover { phase in
                    switch phase {
                    case .active(let p): pointer.value = enabled ? WaveBars.fraction(x: p.x, width: g.size.width) : nil
                    case .ended: pointer.value = nil
                    }
                }
                .gesture(DragGesture(minimumDistance: 0)
                    .onChanged { drag.value = WaveBars.fraction(x: $0.location.x, width: g.size.width) }
                    .onEnded { _ in
                        if let d = drag.value { onSeek(d) }
                        // Back to what the player reports: if the jump didn't take, the bars go back too.
                        drag.value = nil
                    })
                .allowsHitTesting(enabled)
            }
            HStack {
                Text(PlayerClock.label(preview.map { $0 * duration } ?? position))
                    .foregroundColor(preview == nil ? .white.opacity(0.55) : accent)
                Spacer()
                Text(PlayerClock.remaining(position: preview.map { $0 * duration } ?? position, duration: duration))
                    .foregroundColor(.white.opacity(0.55))
            }
            .font(.system(size: 10.5, weight: .medium, design: .monospaced))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L("progress"))
        .accessibilityValue(PlayerClock.spoken(position: position, duration: duration, of: L("progressOf")))
        .accessibilityAdjustableAction { direction in
            guard enabled, duration > 0 else { return }
            let to = position + (direction == .increment ? 10 : -10)
            onSeek(PlayerClock.fraction(position: to, duration: duration))
        }
    }
}

// MARK: - Cinematic

/// Cinematic's progress: a fine line and a small knob, easy to grab (the hit area is taller than the line).
struct CineProgress: View {
    var fraction: Double
    var position: Double
    var duration: Double
    var enabled: Bool
    var onSeek: (Double) -> Void
    @StateObject private var drag = Box<Double?>(nil)
    @StateObject private var hover = Box(false)

    var body: some View {
        let f = drag.value ?? fraction
        let thick = enabled && (hover.value || drag.value != nil)
        let pos = drag.value.map { $0 * duration } ?? position
        HStack(spacing: 10) {
            Text(PlayerClock.label(pos)).frame(minWidth: 34, alignment: .leading)
            GeometryReader { g in
                let knob: CGFloat = thick ? 12 : 9
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.2)).frame(height: thick ? 4 : 3)
                    Capsule().fill(Color.white.opacity(0.92)).frame(width: max(0, g.size.width * f), height: thick ? 4 : 3)
                    Circle().fill(Color.white)
                        .frame(width: knob, height: knob)
                        .shadow(color: .black.opacity(0.4), radius: 2, y: 1)
                        .offset(x: min(max(0, g.size.width * f - knob / 2), g.size.width - knob))
                        .opacity(duration > 0 ? 1 : 0)
                }
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
                .onHover { hover.value = $0 }
                .gesture(DragGesture(minimumDistance: 0)
                    .onChanged { drag.value = WaveBars.fraction(x: $0.location.x, width: g.size.width) }
                    .onEnded { _ in if let d = drag.value { onSeek(d) }; drag.value = nil })
                .allowsHitTesting(enabled)
                .animation(NotchMoves.touch, value: thick)
            }
            Text(PlayerClock.remaining(position: pos, duration: duration)).frame(minWidth: 38, alignment: .trailing)
        }
        .font(.system(size: 11, weight: .medium).monospacedDigit())
        .foregroundColor(.white.opacity(0.62))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L("progress"))
        .accessibilityValue(PlayerClock.spoken(position: position, duration: duration, of: L("progressOf")))
        .accessibilityAdjustableAction { direction in
            guard enabled, duration > 0 else { return }
            onSeek(PlayerClock.fraction(position: position + (direction == .increment ? 10 : -10), duration: duration))
        }
    }
}

/// The play button on an ivory disc, the one bright thing in the controls.
struct PlayDisc: View {
    var playing: Bool
    var size: CGFloat = 40
    var action: () -> Void
    @StateObject private var hover = Box(false)

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle().fill(Color(red: 0.98, green: 0.97, blue: 0.94))
                Image(systemName: playing ? "pause.fill" : "play.fill")
                    .font(.system(size: size * 0.4, weight: .bold))
                    .foregroundColor(Color(white: 0.07))
                    // The triangle's weight sits left of its box: nudged so it looks centered.
                    .offset(x: playing ? 0 : size * 0.04)
                    .contentTransition(.symbolEffect(.replace))
            }
            .frame(width: size, height: size)
            .brightness(hover.value ? 0.04 : 0)
            .shadow(color: .black.opacity(0.35), radius: 6, y: 2)
        }
        .buttonStyle(DiscPress())
        .onHover { hover.value = $0 }
        .animation(NotchMoves.touch, value: hover.value)
        .accessibilityLabel(L(playing ? "cmd.pause" : "cmd.play"))
    }
}

private struct DiscPress: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.9 : 1)
            .opacity(configuration.isPressed && reduceMotion ? 0.75 : 1)
            .animation(NotchMoves.touch, value: configuration.isPressed)
    }
}

/// Remembers which song a cover arrived for. Players keep the old cover for a moment after the song
/// changes (to avoid a flash); the wide picture waits for the new one instead of showing the old artist.
final class ArtOwner: ObservableObject {
    private(set) var image: ObjectIdentifier?
    private(set) var key = ""
    func record(_ img: NSImage?, _ key: String) {
        image = img.map(ObjectIdentifier.init)
        self.key = key
        objectWillChange.send()
    }
    /// A cover not seen before belongs to the song playing now; the one that was there belongs to its song.
    func shows(_ img: NSImage?, for key: String) -> Bool {
        guard let img else { return false }
        return ObjectIdentifier(img) != image || self.key == key
    }
}

/// The cover blurred once, small and off the main thread, instead of a live blur redrawn on every frame
/// of every slide and fade. Kept for the last few covers.
enum BlurredArt {
    private static let cache: NSCache<NSImage, NSImage> = { let c = NSCache<NSImage, NSImage>(); c.countLimit = 8; return c }()
    private static let context = CIContext(options: [.cacheIntermediates: false])
    private static let queue = DispatchQueue(label: "notchuser.blurred-art", qos: .userInitiated)

    static func cached(_ image: NSImage) -> NSImage? { cache.object(forKey: image) }

    static func make(_ image: NSImage) async -> NSImage? {
        if let hit = cache.object(forKey: image) { return hit }
        return await withCheckedContinuation { done in
            queue.async {
                var rect = CGRect(origin: .zero, size: image.size)
                guard let cg = image.cgImage(forProposedRect: &rect, context: nil, hints: nil) else { return done.resume(returning: nil) }
                // About 96 pixels across is plenty for something this soft.
                let scale = min(1, 96 / CGFloat(max(1, cg.width)))
                let small = CIImage(cgImage: cg).transformed(by: CGAffineTransform(scaleX: scale, y: scale))
                let blurred = small.clampedToExtent().applyingGaussianBlur(sigma: 3).cropped(to: small.extent)
                guard let out = context.createCGImage(blurred, from: small.extent) else { return done.resume(returning: nil) }
                let soft = NSImage(cgImage: out, size: NSSize(width: out.width, height: out.height))
                cache.setObject(soft, forKey: image)
                done.resume(returning: soft)
            }
        }
    }
}

/// Cinematic's picture: the cover blurred wide across the right side, the cover itself sharp at the edge,
/// both melting into the black on the left and at the bottom. No cover: the song's colors, then graphite.
struct CinematicArt: View {
    var image: NSImage?
    var accent: Color
    var key: String
    /// How far the picture runs up under the camera's band, where it dissolves into the black.
    var lead: CGFloat = 0
    @StateObject private var owner = ArtOwner()
    // A Box, not @State: this build has no macro plugins (the rest of the app does the same).
    @StateObject private var softBox = Box<NSImage?>(nil)
    private var soft: NSImage? { softBox.value }

    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            let fresh = owner.shows(image, for: key)
            ZStack(alignment: .trailing) {
                // The song's colors: always there underneath, all there is without a cover.
                RadialGradient(colors: [accent.opacity(0.55), accent.opacity(0.12), .clear],
                               center: UnitPoint(x: 0.78, y: 0.35), startRadius: 4, endRadius: w * 0.6)
                if let image, fresh {
                    Group {
                        if let soft {
                            Image(nsImage: soft).resizable().interpolation(.medium).aspectRatio(contentMode: .fill)
                                .frame(width: w, height: h).clipped()
                                .opacity(0.6)
                                .transition(.opacity)
                        }
                        Image(nsImage: image).resizable().interpolation(.high).aspectRatio(contentMode: .fill)
                            .frame(width: min(w * 0.6, h * 1.35), height: h).clipped()
                            .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.5)],
                                                 startPoint: .leading, endPoint: .trailing))
                    }
                    .transition(.opacity)
                    .id(ObjectIdentifier(image))
                }
            }
            .frame(width: w, height: h)
        }
        // Into the panel: gone on the left, where the title is, and toward the progress line.
        .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.55)],
                             startPoint: .leading, endPoint: .trailing))
        // Up into the band with no edge, and down toward the progress line.
        .mask(GeometryReader { g in
            let h = max(1, g.size.height), top = min(lead, h * 0.5)
            LinearGradient(stops: [
                // Black at the top of the band; the picture only starts showing in its lower half.
                .init(color: .clear, location: 0),
                .init(color: .clear, location: top * 0.4 / h),
                .init(color: .black.opacity(0.12), location: top * 0.7 / h),
                .init(color: .black.opacity(0.45), location: top / h),
                .init(color: .black, location: min(0.6, (top + 22) / h)),
                .init(color: .black, location: top / h + (1 - top / h) * 0.55),
                .init(color: .clear, location: 1),
            ], startPoint: .top, endPoint: .bottom)
        })
        .animation(.easeInOut(duration: 0.45), value: image.map(ObjectIdentifier.init))
        .animation(.easeInOut(duration: 0.6), value: key)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task(id: image.map(ObjectIdentifier.init)) {
            guard let image else { softBox.value = nil; return }
            softBox.value = BlurredArt.cached(image)
            if softBox.value == nil { softBox.value = await BlurredArt.make(image) }
        }
        .onAppear { owner.record(image, key) }
        .onChange(of: image.map(ObjectIdentifier.init)) { _, _ in owner.record(image, key) }
        .onChange(of: key) { _, now in
            // A song that keeps the same cover object (same album, cached): accepted after a moment.
            let same = image.map(ObjectIdentifier.init)
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) {
                if key == now, image.map(ObjectIdentifier.init) == same, owner.key != now { owner.record(image, now) }
            }
        }
    }
}

// MARK: - Settings: choosing the layout

/// Cards side by side, each with a small drawing of the layout. Choosing one shows it in the notch.
struct PlayerLayoutPicker: View {
    @ObservedObject var settings = Settings.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 10) {
                ForEach(PlayerLayout.allCases) { layout in
                    LayoutCard(layout: layout, on: settings.playerLayout == layout) {
                        withAnimation(.easeInOut(duration: 0.3)) { settings.playerLayout = layout }
                        NotificationCenter.default.post(name: Settings.previewRequested, object: PlayerLayout.key)
                    }
                }
            }
            if settings.playerLayout == .studio {
                Text(L("layoutWaveNote")).font(.system(size: 11)).foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

private struct LayoutCard: View {
    var layout: PlayerLayout
    var on: Bool
    var action: () -> Void
    @StateObject private var hover = Box(false)

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                LayoutPreview(layout: layout).frame(height: 62)
                HStack(spacing: 5) {
                    Text(layout.title).font(.system(size: 12, weight: .semibold))
                    Spacer(minLength: 0)
                    Image(systemName: on ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(on ? SettingsInk.accent : .white.opacity(0.25))
                }
                Text(layout.hint).font(.system(size: 10.5)).foregroundColor(.secondary)
                    .lineLimit(3).fixedSize(horizontal: false, vertical: true)
            }
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(on ? 0.12 : hover.value ? 0.07 : 0.03)))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(SettingsInk.accent.opacity(on ? 0.95 : 0), lineWidth: 1.5))
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(CardPress())
        .onHover { hover.value = $0 }
        .animation(.easeOut(duration: 0.15), value: hover.value)
        .accessibilityLabel(layout.title)
        .accessibilityHint(layout.hint)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

private struct CardPress: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .brightness(configuration.isPressed ? -0.04 : 0)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// A small drawing of each layout, made of the same shapes: no picture of a real song.
struct LayoutPreview: View {
    var layout: PlayerLayout
    private let warm = Color(red: 0.98, green: 0.56, blue: 0.25)

    var body: some View {
        ZStack {
            Color(red: 0.05, green: 0.05, blue: 0.06)
            switch layout {
            case .studio: studio
            case .cinematic: cinematic
            case .classic: classic
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Color.white.opacity(0.08), lineWidth: 0.5))
        .environment(\.colorScheme, .dark)
        .accessibilityHidden(true)
    }

    private func line(_ w: CGFloat, _ h: CGFloat = 4, _ o: Double = 0.85) -> some View {
        Capsule().fill(Color.white.opacity(o)).frame(width: w, height: h)
    }
    private var cover: some View {
        LinearGradient(colors: [warm, Color(red: 0.45, green: 0.18, blue: 0.12)], startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    private var studio: some View {
        HStack(spacing: 7) {
            cover.frame(width: 40, height: 40).clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                .shadow(color: warm.opacity(0.5), radius: 5)
            VStack(alignment: .leading, spacing: 4) {
                line(38, 4.5, 0.95); line(26, 3, 0.5)
                HStack(spacing: 1.4) {
                    ForEach(0..<22, id: \.self) { i in
                        Capsule().fill(i < 10 ? warm : Color.white.opacity(0.3))
                            .frame(width: 1.3, height: 3 + CGFloat((i * 7) % 6))
                    }
                }
                HStack(spacing: 6) { ForEach(0..<5, id: \.self) { i in Circle().fill(Color.white.opacity(i == 2 ? 0.95 : 0.5)).frame(width: i == 2 ? 5 : 3.5) } }
            }
        }
    }

    private var cinematic: some View {
        ZStack(alignment: .topLeading) {
            cover.mask(LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing))
                .mask(LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom))
                .padding(.leading, 40)
            VStack(alignment: .leading, spacing: 4) {
                line(44, 5.5, 0.95); line(28, 3, 0.5)
                Spacer(minLength: 0)
                ZStack(alignment: .leading) { line(96, 1.5, 0.3); line(44, 1.5, 0.9) }
                HStack(spacing: 8) {
                    ForEach(0..<5, id: \.self) { i in
                        Circle().fill(Color.white.opacity(i == 2 ? 0.95 : 0.5)).frame(width: i == 2 ? 9 : 3.5)
                    }
                }
                .frame(width: 96)
            }
            .padding(9)
        }
    }

    private var classic: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                cover.frame(width: 20, height: 20).clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                VStack(alignment: .leading, spacing: 3) { line(34, 3.5, 0.95); line(22, 2.5, 0.5) }
            }
            ZStack(alignment: .leading) { line(88, 2, 0.25); line(40, 2, 0.85) }
            HStack(spacing: 6) { ForEach(0..<3, id: \.self) { i in Circle().fill(Color.white.opacity(i == 1 ? 0.95 : 0.55)).frame(width: i == 1 ? 6 : 4) } }
                .padding(.horizontal, 8).padding(.vertical, 3)
                .background(Capsule().fill(Color.white.opacity(0.08)))
                .frame(maxWidth: .infinity)
        }
        .padding(.horizontal, 10)
    }
}
