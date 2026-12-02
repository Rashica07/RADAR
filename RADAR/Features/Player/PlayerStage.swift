import SwiftUI

/// What the full player shows: the big cover, or the queue with the cover tucked into the corner.
enum PlayerPanel: Equatable {
    case cover, queue
    var toggled: PlayerPanel { self == .cover ? .queue : .cover }
}

/// Where things sit on the full player, kept pure so it can be tested.
enum PlayerStage {
    static let column: CGFloat = 560
    static let inset: CGFloat = 24
    static let thumb: CGFloat = 56
    static let thumbRadius: CGFloat = 8
    static let cardRadius: CGFloat = 12
    static let grabberHeight: CGFloat = 52

    /// Portrait phones run the cover edge to edge; wide and landscape screens show a centred card.
    static func isFullBleed(_ size: CGSize) -> Bool { size.width <= 600 && size.height > size.width }

    /// On a short screen (a phone on its side) the open queue takes the transport's space, or only
    /// one song would fit.
    static func showsTransport(panel: PlayerPanel, size: CGSize) -> Bool { panel == .cover || size.height >= 500 }

    /// A phone on its side has no height to spare for the volume row.
    static func showsVolume(size: CGSize) -> Bool { size.height >= 500 }

    /// The big cover. `slot` is the free space between the grabber and the title, used by the card.
    static func coverFrame(size: CGSize, slot: CGRect) -> CGRect {
        if isFullBleed(size) {
            return CGRect(x: 0, y: 0, width: size.width, height: min(size.width * 1.3, size.height * 0.6).rounded())
        }
        let side = max(0, min(slot.width, slot.height - 16, 460))
        return CGRect(x: slot.midX - side / 2, y: slot.midY - side / 2, width: side, height: side)
    }

    /// The small cover in the top-left corner of the content column, level with the title row.
    static func thumbFrame(size: CGSize, safeTop: CGFloat) -> CGRect {
        let left = max(0, (size.width - column) / 2) + inset
        return CGRect(x: left, y: safeTop + grabberHeight, width: thumb, height: thumb)
    }

    static func lerp(_ a: CGRect, _ b: CGRect, _ t: CGFloat) -> CGRect {
        CGRect(x: a.minX + (b.minX - a.minX) * t, y: a.minY + (b.minY - a.minY) * t,
               width: max(0, a.width + (b.width - a.width) * t), height: max(0, a.height + (b.height - a.height) * t))
    }

    /// A drag that starts on the queue belongs to the list (it scrolls); anywhere else it can pull the player down.
    static func allowsPull(panel: PlayerPanel, start: CGPoint, list: CGRect) -> Bool {
        panel == .cover || !list.contains(start)
    }
}

/// One cover that travels between the big position and the thumbnail. `progress` is animatable, so
/// the artwork is redrawn at every in-between size instead of being stretched.
struct MorphCover: View, Animatable {
    var progress: CGFloat
    let spec: ArtSpec
    let big: CGRect
    let small: CGRect
    let fullBleed: Bool
    var onTap: () -> Void = {}

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    var body: some View {
        let t = min(max(progress, 0), 1)
        let rect = PlayerStage.lerp(big, small, progress)
        let bigRadius = fullBleed ? 0 : PlayerStage.cardRadius
        let shape = RoundedRectangle(cornerRadius: bigRadius + (PlayerStage.thumbRadius - bigRadius) * t, style: .continuous)
        ArtworkView(spec)
            .frame(width: rect.width, height: rect.height)
            // Keeps the status bar and the grabber readable over a bright cover.
            .overlay(alignment: .top) {
                LinearGradient(colors: [.black.opacity(fullBleed ? 0.5 * (1 - t) : 0), .clear], startPoint: .top, endPoint: .bottom)
                    .frame(height: min(130, rect.height))
            }
            .clipShape(shape)
            // Full bleed: the lower part dissolves into the glow behind, and firms up as it shrinks.
            .mask(LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.55),
                                         .init(color: .black.opacity(fullBleed ? Double(t) : 1), location: 1)],
                                 startPoint: .top, endPoint: .bottom))
            .shadow(color: .black.opacity(fullBleed ? 0.3 * t : 0.35), radius: 20 - 14 * t, y: 8 - 5 * t)
            .contentShape(Rectangle())
            .onTapGesture(perform: onTap)
            .accessibilityElement()
            .accessibilityLabel("Show cover")
            .accessibilityAddTraits(.isButton)
            .accessibilityHidden(t < 0.5)
            .position(x: rect.midX, y: rect.midY)
    }
}

/// The cover's own colours, heavily blurred and dimmed, filling the whole screen behind the player.
struct PlayerBackdrop: View {
    let spec: ArtSpec

    var body: some View {
        ArtworkView(spec)
            .blur(radius: 70, opaque: true)
            .saturation(1.25)
            .overlay(Color.black.opacity(0.32))
            .overlay(LinearGradient(colors: [.clear, .black.opacity(0.5)], startPoint: .center, endPoint: .bottom))
            .clipped()
            .accessibilityHidden(true)
    }
}

/// The queue, drawn straight onto the player's glow. Tap to jump, swipe or ✕ to remove.
struct QueueList: View {
    @Environment(PlayerStore.self) private var player

    var body: some View {
        let catalog = DemoCatalog.shared
        let tracks = player.queueTracks
        if tracks.isEmpty {
            ContentUnavailableView("Queue is empty", systemImage: "list.bullet", description: Text("Play something and it lines up here."))
        } else {
            VStack(spacing: 4) {
                // Fixed above the list, so it stays when the list opens scrolled to the current song.
                HStack {
                    Text("Queue").scaledFont(17, .bold, relativeTo: .headline)
                    Text("\(tracks.count)").scaledFont(15, relativeTo: .subheadline, monospacedDigit: true).opacity(0.6)
                    Spacer()
                    if !player.upcomingTracks.isEmpty {
                        Button("Clear upcoming") { withAnimation { player.clearUpcoming() } }
                            .scaledFont(13, .semibold, relativeTo: .footnote).opacity(0.8)
                            .frame(minHeight: 32)
                    }
                }
                ScrollViewReader { proxy in
                    List {
                        ForEach(Array(tracks.enumerated()), id: \.offset) { i, t in
                            row(i, t, catalog: catalog).modifier(QueueRowStyle()).id(i)
                        }
                    }
                    .listStyle(.plain)
                    .scrollContentBackground(.hidden)
                    .mask(LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.9),
                                                 .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
                    // Open on the song that is playing.
                    .onAppear { if player.queue.index > 0 { proxy.scrollTo(player.queue.index, anchor: .top) } }
                }
            }
        }
    }

    private func row(_ i: Int, _ t: Track, catalog: DemoCatalog) -> some View {
        let current = i == player.queue.index
        return HStack(spacing: 12) {
            Button { player.jump(to: i) } label: {
                HStack(spacing: 12) {
                    ArtworkView(catalog.art(for: t)).frame(width: 44, height: 44).clipShape(.rect(cornerRadius: 6))
                    VStack(alignment: .leading, spacing: 1) {
                        Text(t.title).scaledFont(15, .semibold, relativeTo: .subheadline).lineLimit(1)
                            .foregroundStyle(current ? Color.radarAccent : .white)
                        Text(catalog.artistName(for: t)).scaledFont(13, relativeTo: .footnote).opacity(0.65).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(current ? .isSelected : [])
            if current {
                Image(systemName: "waveform").foregroundStyle(Color.radarAccent).frame(width: 36, height: 44)
                    .symbolEffect(.variableColor.iterative, isActive: player.isPlaying)
                    .accessibilityHidden(true)
            } else {
                Button { withAnimation { player.removeAt(i) } } label: {
                    Image(systemName: "xmark").font(.system(size: 13, weight: .semibold)).opacity(0.6)
                        .frame(width: 36, height: 44).contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Remove \(t.title) from queue")
            }
        }
        .swipeActions { Button(role: .destructive) { player.removeAt(i) } label: { Label("Remove", systemImage: "trash") } }
    }
}

private struct QueueRowStyle: ViewModifier {
    func body(content: Content) -> some View {
        content
            .listRowInsets(EdgeInsets(top: 5, leading: 0, bottom: 5, trailing: 0))
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
    }
}
