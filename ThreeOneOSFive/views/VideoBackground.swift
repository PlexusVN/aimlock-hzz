import SwiftUI
import UIKit
import AVFoundation
import Combine

enum AppBackgroundVideo: String {
    case login = "login-backgroud"
    case main = "app-backgroud"

    var loopTimeRange: CMTimeRange {
        switch self {
        case .login:
            // The original file has 290 picture frames, followed by 460 black
            // frames. Loop the picture range without rewriting the MP4 bytes.
            return CMTimeRange(start: .zero, duration: CMTime(value: 290, timescale: 25))
        case .main:
            return .invalid
        }
    }

    func resourceURL(extension fileExtension: String, poster: Bool = false) -> URL? {
        let name = rawValue + (poster ? "-poster" : "")
        return Bundle.main.url(forResource: name, withExtension: fileExtension, subdirectory: "Backgrounds")
            ?? Bundle.main.url(forResource: name, withExtension: fileExtension, subdirectory: "Resources/Backgrounds")
            ?? Bundle.main.url(forResource: name, withExtension: fileExtension)
    }
}

private struct AppVideoBackgroundEnvironmentKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var hasAppVideoBackground: Bool {
        get { self[AppVideoBackgroundEnvironmentKey.self] }
        set { self[AppVideoBackgroundEnvironmentKey.self] = newValue }
    }
}

/// One native decoder behind the entire app. The original bundled MP4 is read
/// directly; no export, downsampling, bitrate cap or display-frame timer runs.
struct AppVideoBackdrop: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    let video: AppBackgroundVideo
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var opaque

    var body: some View {
        ZStack {
            AppTheme.gamingBackground
            if !opaque {
                BackgroundVideoSurface(video: video, isActive: scenePhase == .active, reduceMotion: reduceMotion)
                    .saturation(0)
                // Preserve the movie's highlights unless increased contrast is requested.
                AppTheme.gamingBackground.opacity(contrast == .increased ? 0.78 : (scheme == .dark ? 0.32 : 0.35))
                CrystalEmblem()
                    .fill(Color(white: scheme == .dark ? 0.97 : 0.065))
                    .opacity(contrast == .increased ? 0.10 : (scheme == .dark ? 0.26 : 0.22))
                    .blur(radius: 1.5)
                SilverAura(isActive: scenePhase == .active && !reduceMotion)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Original crystal-wing mark, drawn on a 390 x 800 canvas and aspect-filled.
private struct CrystalEmblem: Shape {
    func path(in rect: CGRect) -> Path {
        let scale = max(rect.width / 390, rect.height / 800)
        let origin = CGPoint(x: rect.midX - 195 * scale, y: rect.midY - 400 * scale)
        let outlines: [[(CGFloat, CGFloat)]] = [
            [(195, 120), (232, 300), (195, 520), (158, 300)],
            [(148, 290), (20, 200), (70, 330), (10, 340), (150, 440), (135, 370)],
            [(242, 290), (370, 200), (320, 330), (380, 340), (240, 440), (255, 370)],
            [(195, 540), (250, 600), (195, 720), (140, 600)]
        ]
        var path = Path()
        for outline in outlines {
            path.addLines(outline.map { CGPoint(x: origin.x + $0.0 * scale, y: origin.y + $0.1 * scale) })
            path.closeSubpath()
        }
        return path
    }
}

/// Slow silver light so glass has something to refract. One animation for the
/// whole app; it rests off-screen, with Reduce Motion and in Low Power Mode.
private struct SilverAura: View {
    let isActive: Bool
    @Environment(\.colorScheme) private var scheme
    @State private var lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
    @State private var drifted = false

    var body: some View {
        let light = scheme == .dark ? Color.white.opacity(0.13) : Color.white.opacity(0.85)
        ZStack {
            orb(light, size: 420).offset(x: drifted ? -90 : -150, y: drifted ? -230 : -290)
            orb(scheme == .dark ? light.opacity(0.7) : Color.black.opacity(0.07), size: 380)
                .offset(x: drifted ? 110 : 170, y: drifted ? 60 : 150)
            orb(light.opacity(0.6), size: 340).offset(x: drifted ? -40 : -140, y: drifted ? 330 : 290)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear { drift() }
        .onChange(of: isActive) { _ in drift() }
        .onReceive(NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange)
            .receive(on: DispatchQueue.main)) { _ in
            lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
            drift()
        }
    }

    private func orb(_ color: Color, size: CGFloat) -> some View {
        Circle()
            .fill(RadialGradient(colors: [color, .clear], center: .center,
                                 startRadius: 0, endRadius: size / 2))
            .frame(width: size, height: size)
    }

    private func drift() {
        if isActive && !lowPower {
            withAnimation(.easeInOut(duration: 14).repeatForever(autoreverses: true)) { drifted = true }
        } else {
            withAnimation(.linear(duration: 0.2)) { drifted = false }
        }
    }
}

@MainActor
private struct BackgroundVideoSurface: UIViewRepresentable {
    let video: AppBackgroundVideo
    let isActive: Bool
    let reduceMotion: Bool

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> BackgroundVideoView {
        let view = BackgroundVideoView()
        context.coordinator.attach(view)
        context.coordinator.update(video: video, isActive: isActive, reduceMotion: reduceMotion)
        return view
    }

    func updateUIView(_ uiView: BackgroundVideoView, context: Context) {
        context.coordinator.update(video: video, isActive: isActive, reduceMotion: reduceMotion)
    }

    static func dismantleUIView(_ uiView: BackgroundVideoView, coordinator: Coordinator) {
        coordinator.stop()
    }

    @MainActor
    final class Coordinator {
        private let player = AVQueuePlayer()
        private var looper: AVPlayerLooper?
        private weak var view: BackgroundVideoView?
        private var selectedVideo: AppBackgroundVideo?
        private var hasFailed = false
        private var active = false
        private var motionReduced = false
        private var generation = 0
        private var itemObservation: NSKeyValueObservation?
        private var currentItemObservation: NSKeyValueObservation?
        private var displayObservation: NSKeyValueObservation?
        private var loopObservation: NSKeyValueObservation?
        private var failureNotification: NSObjectProtocol?

        init() {
            player.isMuted = true
            player.volume = 0
            player.preventsDisplaySleepDuringVideoPlayback = false
            // Advance to the next queued item; the looper keeps another pass ready.
            player.actionAtItemEnd = .advance
            // Background video must not configure AVAudioSession: AirLift's
            // existing keepalive/audio behavior owns that separate session.
        }

        func attach(_ view: BackgroundVideoView) {
            self.view = view
            view.playerLayer.player = player
            displayObservation = view.playerLayer.observe(\.isReadyForDisplay, options: [.initial, .new]) { [weak self] _, _ in
                DispatchQueue.main.async { self?.updatePresentation() }
            }
            currentItemObservation = player.observe(\.currentItem, options: [.initial, .new]) { [weak self] _, _ in
                DispatchQueue.main.async { self?.observeCurrentItem() }
            }
        }

        func update(video: AppBackgroundVideo, isActive: Bool, reduceMotion: Bool) {
            active = isActive
            motionReduced = reduceMotion
            if selectedVideo != video {
                selectedVideo = video
                load(video)
            }
            updatePlayback()
        }

        private func load(_ video: AppBackgroundVideo) {
            generation += 1
            player.pause()
            looper?.disableLooping()
            looper = nil
            loopObservation = nil
            itemObservation = nil
            removeFailureNotification()
            player.removeAllItems()
            hasFailed = false
            view?.poster.image = video.resourceURL(extension: "png", poster: true).flatMap {
                UIImage(contentsOfFile: $0.path)
            }
            view?.poster.isHidden = false
            view?.playerLayer.isHidden = true

            // In Reduce Motion the source-resolution lossless poster provides
            // a stable first frame without continuously decoding the video.
            guard !motionReduced else { return }
            preparePlayer(video)
        }

        private func preparePlayer(_ video: AppBackgroundVideo) {
            guard let url = video.resourceURL(extension: "mp4") else {
                hasFailed = true
                return
            }
            let item = AVPlayerItem(url: url)
            // AVPlayerLayer/AVFoundation retains source frame timing and color
            // conversion. The player layer is exactly the viewport bounds;
            // aspect fill uses only the minimum centered scale needed to cover
            // them, without any extra transform or scale on the video layer.
            // Differing aspect ratios crop edges rather than adding black bars.
            // The retained looper queues the next pass before the current one ends.
            let loop = AVPlayerLooper(player: player, templateItem: item, timeRange: video.loopTimeRange)
            looper = loop
            let selectedGeneration = generation
            loopObservation = loop.observe(\.status, options: [.initial, .new]) { [weak self] loop, _ in
                guard loop.status == .failed else { return }
                DispatchQueue.main.async {
                    guard let self, self.generation == selectedGeneration else { return }
                    self.fail()
                }
            }
            observeCurrentItem()
        }

        private func observeCurrentItem() {
            itemObservation = nil
            removeFailureNotification()
            guard let item = player.currentItem else { return }
            let selectedGeneration = generation
            itemObservation = item.observe(\.status, options: [.initial, .new]) { [weak self] item, _ in
                let failed = item.status == .failed
                DispatchQueue.main.async {
                    guard let self, self.generation == selectedGeneration else { return }
                    if failed { self.fail() } else { self.updatePlayback() }
                }
            }
            failureNotification = NotificationCenter.default.addObserver(
                forName: .AVPlayerItemFailedToPlayToEndTime, object: item, queue: .main
            ) { [weak self] _ in
                DispatchQueue.main.async {
                    guard let self, self.generation == selectedGeneration else { return }
                    self.fail()
                }
            }
            updatePresentation()
        }

        private func updatePlayback() {
            if motionReduced {
                player.pause()
            } else if active && !hasFailed {
                if looper == nil, let selectedVideo { preparePlayer(selectedVideo) }
                if !hasFailed { player.play() }
            } else {
                player.pause()
            }
            updatePresentation()
        }

        private func updatePresentation() {
            guard let view else { return }
            let displayVideo = !motionReduced && !hasFailed && view.playerLayer.isReadyForDisplay
            // Keep the decoding layer attached while its first frame loads;
            // the opaque poster covers it until AVFoundation is ready.
            view.playerLayer.isHidden = motionReduced || hasFailed
            view.poster.isHidden = displayVideo
        }

        private func fail() {
            hasFailed = true
            player.pause()
            updatePresentation()
        }

        private func removeFailureNotification() {
            if let failureNotification { NotificationCenter.default.removeObserver(failureNotification) }
            failureNotification = nil
        }

        func stop() {
            generation += 1
            active = false
            player.pause()
            looper?.disableLooping()
            looper = nil
            loopObservation = nil
            itemObservation = nil
            currentItemObservation = nil
            displayObservation = nil
            removeFailureNotification()
            player.removeAllItems()
            view?.playerLayer.player = nil
            view = nil
        }
    }
}

@MainActor
private final class BackgroundVideoView: UIView {
    let playerLayer = AVPlayerLayer()
    let poster = UIImageView()

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isUserInteractionEnabled = false
        accessibilityElementsHidden = true
        playerLayer.videoGravity = .resizeAspectFill
        layer.addSublayer(playerLayer)
        poster.contentMode = .scaleAspectFill
        poster.clipsToBounds = true
        addSubview(poster)
        clipsToBounds = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        playerLayer.frame = bounds
        CATransaction.commit()
        poster.frame = bounds
    }
}
