import SwiftUI

/// Spotify-style mini player: a rounded plate tinted from the cover, white ink, a hairline progress
/// line at the bottom. Tap opens the full player; the buttons act in place.
struct MiniPlayerBar: View {
    @Environment(PlayerStore.self) private var player
    @Environment(LibraryStore.self) private var library
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var dragX: CGFloat = 0
    @State private var skips = 0
    /// Width of the soft edge, as a share of the text area: zero at rest, full once the words are moving.
    private var edgeFade: CGFloat { 0.16 * min(abs(dragX) / 30, 1) }

    var body: some View {
        if let track = player.current {
            let catalog = DemoCatalog.shared
            let art = catalog.art(for: track)
            let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    Button { withAnimation(RadarUI.Motion.layer) { player.expanded = true } } label: {
                        HStack(spacing: 10) {
                            ArtworkView(art).frame(width: 40, height: 40).clipShape(.rect(cornerRadius: 6))
                                .id(track.id)
                                .transition(.opacity.combined(with: .scale(scale: 0.97)))
                            // Only the words travel with the finger; the plate stays and its colour morphs.
                            VStack(alignment: .leading, spacing: 1) {
                                Text(track.title).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                                Text(player.isDemoPlayback ? "Demo playback" : catalog.artistName(for: track))
                                    .font(.system(size: 12)).opacity(0.7).lineLimit(1)
                            }
                            .offset(x: dragX)
                            .blur(radius: min(abs(dragX) / 14, 9))
                            .opacity(1 - min(abs(dragX) / MiniPlayerBar.textTravel, 1) * 0.85)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .clipped()
                            // Soft, blurred sides: the words dissolve into the edges instead of being cut off.
                            .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: edgeFade),
                                                         .init(color: .black, location: 1 - edgeFade), .init(color: .clear, location: 1)],
                                                 startPoint: .leading, endPoint: .trailing))
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Open player, \(track.title)")
                    Button { _ = library.toggleSave(track.id) } label: {
                        Image(systemName: library.isSaved(track.id) ? "heart.fill" : "heart")
                            .font(.system(size: 18)).frame(width: 36, height: 40)
                            .foregroundStyle(library.isSaved(track.id) ? Color.radarSignal : .white)
                    }
                    .accessibilityLabel(library.isSaved(track.id) ? "Remove from Saved" : "Save")
                    Button { player.toggle() } label: {
                        Image(systemName: player.isPlaying ? "pause.fill" : "play.fill")
                            .font(.system(size: 20)).frame(width: 36, height: 40)
                            .contentTransition(.symbolEffect(.replace))
                    }
                    .accessibilityLabel(player.isPlaying ? "Pause" : "Play")
                }
                .padding(.horizontal, 8).padding(.top, 8).padding(.bottom, 6)
                Capsule().fill(.white.opacity(0.25)).frame(height: 2).padding(.horizontal, 10).padding(.bottom, 6)
                    .overlay(alignment: .leading) {
                        GeometryReader { g in Capsule().fill(.white).frame(width: g.size.width * player.fraction) }
                            .frame(height: 2).padding(.horizontal, 10).padding(.bottom, 6)
                    }
            }
            .foregroundStyle(.white)
            .background(art.palette.tint, in: shape)
            .overlay(shape.strokeBorder(RadarUI.Hairline.color(scheme, emphasis: 1.4), lineWidth: 1))
            .highPriorityGesture(swipe)
            .sensoryFeedback(.impact(weight: .light), trigger: skips)
            .padding(.horizontal, 26).padding(.bottom, 2)
            .animation(RadarUI.Motion.settle, value: track.id)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }
}

extension MiniPlayerBar {
    /// How far the words travel to leave one side (and arrive from the other); about the width of the text area.
    static let textTravel: CGFloat = 220

    /// Drag the plate sideways: left skips to the next track, right to the previous one.
    private var swipe: some Gesture {
        DragGesture(minimumDistance: 14, coordinateSpace: .global)
            .onChanged { v in
                guard abs(v.translation.width) > abs(v.translation.height) || dragX != 0 else { return }
                dragX = v.translation.width * 0.8
            }
            .onEnded { v in
                let width = UIScreen.main.bounds.width
                switch MiniSwipe.decision(translation: v.translation.width, predicted: v.predictedEndTranslation.width) {
                case .next: commit(direction: -1, width: width) { player.next() }
                case .previous: commit(direction: 1, width: width) { player.skipBack() }
                case .none: withAnimation(RadarUI.Motion.settle) { dragX = 0 }
                }
            }
    }

    /// Slide the old song out, swap, slide the new one in from the opposite side.
    private func commit(direction: CGFloat, width: CGFloat, action: @escaping () -> Void) {
        skips += 1
        if reduceMotion { action(); withAnimation(.easeOut(duration: 0.15)) { dragX = 0 }; return }
        withAnimation(.easeIn(duration: 0.16)) { dragX = direction * Self.textTravel } completion: {
            action()
            var t = Transaction(); t.disablesAnimations = true
            withTransaction(t) { dragX = -direction * Self.textTravel }
            // Let that start position be drawn first; animating in the same pass would skip it.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.04) {
                withAnimation(RadarUI.Motion.page) { dragX = 0 }
            }
        }
    }
}

/// A sideways drag on the mini player skips when it goes far enough or is flicked.
enum MiniSwipe {
    enum Decision: Equatable { case next, previous, none }
    static func decision(translation: CGFloat, predicted: CGFloat) -> Decision {
        if translation < -70 || (translation < -24 && predicted < -160) { return .next }
        if translation > 70 || (translation > 24 && predicted > 160) { return .previous }
        return .none
    }
}

/// Full-screen player: the cover bleeds into a glow of its own colours, and tucks into the corner
/// when the queue opens. Drag down to close.
struct NowPlayingScreen: View {
    @Environment(PlayerStore.self) private var player
    @Environment(LibraryStore.self) private var library
    @State private var scrubbing: Double?
    @State private var pull: CGFloat = 0
    @State private var panel = PlayerPanel.cover
    @State private var coverSlot = CGRect.zero
    @State private var queueFrame = CGRect.zero
    @State private var armed = false
    @State private var closing = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// The layer ignores the safe area so it fills the screen while it moves; content is padded back by hand.
    private static var safeInsets: UIEdgeInsets {
        (UIApplication.shared.connectedScenes.first as? UIWindowScene)?.keyWindow?.safeAreaInsets ?? .zero
    }

    var body: some View {
        GeometryReader { geo in
            let progress = min(max(pull, 0) / max(geo.size.height, 1), 1)
            ZStack {
                Color.radarBg.ignoresSafeArea()
                ZStack {
                if let track = player.current {
                    let catalog = DemoCatalog.shared
                    let art = catalog.art(for: track)
                    PlayerBackdrop(spec: art)
                        .frame(width: geo.size.width, height: geo.size.height)
                        .id(track.id)
                        .transition(.opacity)
                    // Behind the controls, so the title can sit on the faded foot of the cover.
                    MorphCover(progress: panel == .queue ? 1 : 0, spec: art,
                               big: PlayerStage.coverFrame(size: geo.size, slot: coverSlot),
                               small: PlayerStage.thumbFrame(size: geo.size, safeTop: Self.safeInsets.top),
                               fullBleed: PlayerStage.isFullBleed(geo.size),
                               onTap: { show(.cover) })
                        .allowsHitTesting(panel == .queue)
                        .id(track.id)
                        .transition(.opacity)
                    VStack(spacing: 0) {
                        grabber
                        if panel == .cover {
                            Color.clear
                                .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("player")) } action: { coverSlot = $0 }
                        }
                        // One title row in both layouts, so it travels up beside the thumbnail.
                        titleRow(track, catalog: catalog)
                        if panel == .queue {
                            QueueList()
                                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { queueFrame = $0 }
                                .padding(.top, 8)
                                // Arrives once the cover has made room, and leaves before it grows back.
                                .transition(.asymmetric(insertion: .opacity.animation(.easeOut(duration: 0.22).delay(0.26)),
                                                        removal: .opacity.animation(.easeOut(duration: 0.1))))
                        }
                        if PlayerStage.showsTransport(panel: panel, size: geo.size) {
                            scrubber
                            controls
                        }
                        bottomRow(track)
                    }
                    .padding(.horizontal, PlayerStage.inset)
                    .padding(.top, Self.safeInsets.top).padding(.bottom, Self.safeInsets.bottom + 8)
                    .frame(maxWidth: PlayerStage.column)
                } else {
                    Color.radarBg.ignoresSafeArea()
                }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .coordinateSpace(.named("player"))
                .animation(.easeInOut(duration: 0.5), value: player.current?.id)
                .foregroundStyle(.white)
                .environment(\.colorScheme, .dark)
            }
            // The whole layer moves, background included, so the tabs show through as it leaves.
            .clipShape(.rect(cornerRadius: min(progress * 400, 36), style: .continuous))
            .scaleEffect(1 - progress * 0.06, anchor: .bottom)
            .offset(y: SheetDismiss.follow(pull))
            .gesture(
                DragGesture(minimumDistance: 8, coordinateSpace: .global)
                    .onChanged { v in
                        guard !closing, pull != 0 || (abs(v.translation.height) > abs(v.translation.width)
                            && PlayerStage.allowsPull(panel: panel, start: v.startLocation, list: queueFrame)) else { return }
                        pull = v.translation.height
                        let past = SheetDismiss.shouldDismiss(translation: pull, predicted: pull, height: geo.size.height)
                        if past != armed { armed = past }
                    }
                    .onEnded { v in if pull != 0 { release(v, height: geo.size.height) } }
            )
            .sensoryFeedback(.impact(weight: .light), trigger: armed)
        }
        .ignoresSafeArea()
        .transition(.asymmetric(insertion: .move(edge: .bottom), removal: .identity))
    }

    /// Release: carry the finger's speed into the spring, either off the screen or back to rest.
    private func release(_ v: DragGesture.Value, height: CGFloat) {
        let dismiss = SheetDismiss.shouldDismiss(translation: v.translation.height, predicted: v.predictedEndTranslation.height, height: height)
        let target: CGFloat = dismiss ? height : 0
        let velocity = SheetDismiss.relativeVelocity(velocity: v.velocity.height, from: pull, to: target)
        let animation: Animation = reduceMotion
            ? .easeOut(duration: 0.18)
            : .interpolatingSpring(mass: 1, stiffness: 160, damping: 26, initialVelocity: velocity)
        if dismiss {
            closing = true
            withAnimation(animation, completionCriteria: .logicallyComplete) { pull = height } completion: {
                var t = Transaction(); t.disablesAnimations = true
                withTransaction(t) { player.expanded = false; pull = 0; closing = false }
            }
        } else {
            withAnimation(animation) { pull = 0 }
        }
    }

    private func close() {
        guard !closing else { return }
        closing = true
        let h = UIScreen.main.bounds.height
        withAnimation(reduceMotion ? .easeOut(duration: 0.18) : .spring(response: 0.4, dampingFraction: 1), completionCriteria: .logicallyComplete) { pull = h } completion: {
            var t = Transaction(); t.disablesAnimations = true
            withTransaction(t) { player.expanded = false; pull = 0; closing = false }
        }
    }

    private func show(_ next: PlayerPanel) {
        withAnimation(reduceMotion ? nil : .spring(response: 0.42, dampingFraction: 0.88)) { panel = next }
    }

    private var grabber: some View {
        Button(action: close) {
            VStack(spacing: 7) {
                Capsule().fill(.white.opacity(0.7)).frame(width: 38, height: 5)
                Text(player.isDemoPlayback ? "DEMO PLAYBACK" : "NOW PLAYING").font(.system(size: 10, weight: .bold)).kerning(1.6).opacity(0.75)
            }
            .padding(.top, 6)
            .frame(maxWidth: .infinity, alignment: .center)
            .frame(height: PlayerStage.grabberHeight, alignment: .top)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Close player")
    }

    private func titleRow(_ track: Track, catalog: DemoCatalog) -> some View {
        let compact = panel == .queue
        return HStack(spacing: 4) {
            VStack(alignment: .leading, spacing: 2) {
                Text(track.title).font(.system(size: compact ? 17 : 24, weight: .bold)).lineLimit(1).minimumScaleFactor(0.7)
                Text(catalog.artistName(for: track)).font(.system(size: compact ? 14 : 16)).opacity(0.7).lineLimit(1)
                if let error = player.playbackError {
                    Label(error, systemImage: "exclamationmark.triangle").font(.footnote).foregroundStyle(Color.radarSignal)
                }
            }
            // The two lines travel as one block; without this they cross over while the size changes.
            .geometryGroup()
            Spacer(minLength: 8)
            Button { _ = library.toggleSave(track.id) } label: {
                Image(systemName: library.isSaved(track.id) ? "heart.fill" : "heart").font(.system(size: 22))
                    .foregroundStyle(library.isSaved(track.id) ? Color.radarSignal : .white)
                    .frame(width: 44, height: 44)
                    .symbolEffect(.bounce, value: library.isSaved(track.id))
            }
            .sensoryFeedback(.success, trigger: library.isSaved(track.id)) { _, new in new }
            .accessibilityLabel(library.isSaved(track.id) ? "Remove from Saved" : "Save")
            Menu { TrackMenu(track: track) } label: {
                Image(systemName: "ellipsis").font(.system(size: 16, weight: .semibold))
                    .frame(width: 32, height: 32).background(Circle().fill(.white.opacity(0.14)))
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .accessibilityLabel("More")
        }
        .padding(.leading, compact ? PlayerStage.thumb + 12 : 0)
        .frame(minHeight: PlayerStage.thumb)
    }

    private var scrubber: some View {
        VStack(spacing: 0) {
            ScrubBar(fraction: scrubbing ?? player.fraction, onChange: { scrubbing = $0 }, onCommit: { player.seek(fraction: $0); scrubbing = nil })
            HStack {
                Text(Format.time((scrubbing ?? player.fraction) * player.duration))
                Spacer()
                Text("-" + Format.time(player.duration - (scrubbing ?? player.fraction) * player.duration))
            }
            .font(.system(size: 12).monospacedDigit()).opacity(0.7)
        }
        .padding(.top, 8)
    }

    private var controls: some View {
        HStack {
            Button { player.toggleShuffle() } label: {
                Image(systemName: "shuffle").font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(player.shuffle ? Color.radarAccent : .white).frame(width: 48, height: 48)
            }.accessibilityLabel("Shuffle").accessibilityAddTraits(player.shuffle ? .isSelected : [])
            Spacer()
            Button { player.previous() } label: { Image(systemName: "backward.fill").font(.system(size: 28)).frame(width: 56, height: 56) }
                .accessibilityLabel("Previous track")
            Spacer()
            Button { player.toggle() } label: {
                Image(systemName: player.isPlaying ? "pause.fill" : "play.fill").font(.system(size: 30))
                    .foregroundStyle(Color.radarCharcoal)
                    .frame(width: 70, height: 70).background(Circle().fill(.white))
                    .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(PressScale())
            .accessibilityLabel(player.isPlaying ? "Pause" : "Play")
            Spacer()
            Button { player.next() } label: { Image(systemName: "forward.fill").font(.system(size: 28)).frame(width: 56, height: 56) }
                .accessibilityLabel("Next track")
            Spacer()
            Button { player.cycleRepeat() } label: {
                Image(systemName: player.repeatMode == .one ? "repeat.1" : "repeat").font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(player.repeatMode == .off ? .white : Color.radarAccent).frame(width: 48, height: 48)
            }.accessibilityLabel("Repeat \(player.repeatMode.rawValue)")
        }
        .padding(.top, 4)
        .sensoryFeedback(.selection, trigger: player.repeatMode)
        .sensoryFeedback(.selection, trigger: player.shuffle)
    }

    private func bottomRow(_ track: Track) -> some View {
        HStack {
            if let item = Optional("\(track.title) · \(DemoCatalog.shared.artistName(for: track))") {
                ShareLink(item: item) { Image(systemName: "square.and.arrow.up").font(.system(size: 18)).frame(width: 44, height: 44) }
            }
            Spacer()
            Button { show(panel.toggled) } label: {
                Image(systemName: "list.bullet").font(.system(size: 20))
                    .frame(width: 44, height: 44)
                    .background(Circle().fill(.white.opacity(panel == .queue ? 0.2 : 0)))
            }
            .accessibilityLabel("Queue")
            .accessibilityAddTraits(panel == .queue ? .isSelected : [])
            .sensoryFeedback(.selection, trigger: panel)
        }
        .padding(.top, 4)
    }
}

/// Buttons ease to 0.97 while pressed.
struct PressScale: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.scaleEffect(configuration.isPressed ? 0.94 : 1).animation(RadarUI.Motion.settle, value: configuration.isPressed)
    }
}

/// When far enough or flicked hard enough, a pull-down closes the player.
enum SheetDismiss {
    static func shouldDismiss(translation: CGFloat, predicted: CGFloat, height: CGFloat) -> Bool {
        guard translation > 0 else { return false }
        return translation > height * 0.25 || (translation > 40 && predicted > height * 0.45)
    }

    /// Finger movement to layer movement: 1:1 downwards, resisted upwards (nothing to reveal there).
    static func follow(_ pull: CGFloat) -> CGFloat {
        guard pull < 0 else { return pull }
        let limit: CGFloat = 60
        return -(limit * -pull / (limit + -pull))
    }

    /// `initialVelocity` for `interpolatingSpring` is in "distances per second": the finger's speed
    /// divided by how far the layer still has to travel. Only speed towards the target counts, and it
    /// is capped so a wild flick can't make the spring overshoot the screen.
    static func relativeVelocity(velocity: CGFloat, from: CGFloat, to: CGFloat) -> Double {
        let distance = to - from
        guard abs(distance) > 1 else { return 0 }
        let v = Double(velocity / distance)
        return min(max(v, 0), 12)
    }
}
