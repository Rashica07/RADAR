import SwiftUI
import MediaPlayer

/// The volume row under the transport. On a phone it is the system's own volume control (it follows
/// the side buttons and offers AirPlay), drawn in the player's white. The simulator has no system
/// volume, so there it moves the app's player volume instead.
struct VolumeBar: View {
    @Environment(PlayerStore.self) private var player

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "speaker.fill").font(.system(size: 12)).opacity(0.7).accessibilityHidden(true)
            #if targetEnvironment(simulator)
            ScrubBar(fraction: player.volume, label: "Volume", onChange: { player.setVolume($0) }, onCommit: { player.setVolume($0) })
            #else
            SystemVolumeSlider().frame(height: 28)
            #endif
            Image(systemName: "speaker.wave.3.fill").font(.system(size: 12)).opacity(0.7).accessibilityHidden(true)
        }
    }
}

private struct SystemVolumeSlider: UIViewRepresentable {
    func makeUIView(context: Context) -> MPVolumeView {
        let view = MPVolumeView(frame: .zero)
        view.tintColor = .white
        view.setMinimumVolumeSliderImage(Self.track(.white), for: .normal)
        view.setMaximumVolumeSliderImage(Self.track(UIColor.white.withAlphaComponent(0.25)), for: .normal)
        view.setVolumeThumbImage(Self.thumb(), for: .normal)
        return view
    }

    func updateUIView(_ view: MPVolumeView, context: Context) {}

    private static func track(_ color: UIColor) -> UIImage {
        let size = CGSize(width: 11, height: 5)
        return UIGraphicsImageRenderer(size: size).image { _ in
            color.setFill()
            UIBezierPath(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: 2.5).fill()
        }.resizableImage(withCapInsets: UIEdgeInsets(top: 0, left: 5, bottom: 0, right: 5))
    }

    private static func thumb() -> UIImage {
        let size = CGSize(width: 12, height: 12)
        return UIGraphicsImageRenderer(size: size).image { context in
            UIColor.white.setFill()
            context.cgContext.fillEllipse(in: CGRect(origin: .zero, size: size))
        }
    }
}
