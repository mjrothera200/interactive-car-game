import SwiftUI
import AVFoundation
import UIKit

/// "Spin for a Story": shown in a sheet over the category step. A prize wheel with the category's stories on it spins, clicks past each wedge, slows down and
/// lands on the template that was drawn. The draw happens first (`SillyStoryTemplateLibrary.draw`), so the wheel only
/// shows the pick; it can't change it.
///
/// Sounds are our own (`Sounds/spin-tick.wav`, `Sounds/spin-ding.wav`, generated for this app), played through the
/// app's audio session so they are heard with the ring/silent switch on silent too; phase 2 may replace them with the
/// theme-music package.
struct SillyStorySpinStep: View {
    /// The stories on the wheel (eligible templates in the category); `winner` is one of them.
    let options: [SillyStoryTemplate]
    let winner: SillyStoryTemplate
    /// Who plays which part in the winning story, shown as "Starring" once the wheel lands.
    let cast: [GameCastMember]
    /// "Play in Reading Mode": straight into play on the screen.
    var onStart: () -> Void
    var onSpinAgain: (() -> Void)?
    /// "Play in Audio Mode": the host collects the words by voice instead of typing.
    var onStartAudio: (() -> Void)?

    /// Always this many wedges: with fewer stories than this, they repeat around the wheel.
    private static let wedgeCount = 8
    private static let spinSeconds = 4.2

    @State private var rotation: Double = 0          // degrees, clockwise
    @State private var spinning = false
    @State private var landed = false
    @State private var spinTask: Task<Void, Never>?

    private var wedges: [SillyStoryTemplate] {
        guard !options.isEmpty else { return [winner] }
        return (0..<Self.wedgeCount).map { options[$0 % options.count] }
    }

    private var wedgeAngle: Double { 360 / Double(wedges.count) }

    var body: some View {
        VStack(spacing: 20) {
            Text(landed ? winner.title : "Spin for a Story")
                .font(.wpSerif(26, weight: .bold))
                .foregroundStyle(WPColor.ink)
                .multilineTextAlignment(.center)
                .animation(.easeInOut, value: landed)
                .padding(.top, 16)

            ScrollView {
                VStack(spacing: 16) {
                    ZStack(alignment: .top) {
                        wheel
                            .rotationEffect(.degrees(rotation))
                            .padding(.top, 18)
                        pointer
                    }
                    // Once it lands the wheel steps back so the cast fits on screen.
                    .frame(maxWidth: landed ? 200 : 340)
                    .animation(.spring(duration: 0.5), value: landed)

                    if landed {
                        StarringCard(cast: cast)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                }
                .padding(.horizontal, 20)
            }

            VStack(spacing: 8) {
                PrimaryPillButton(title: landed ? "Play in Reading Mode" : (spinning ? "Spinning…" : "Spin!"),
                                  systemImage: landed ? "book.fill" : "arrow.clockwise") {
                    if landed { onStart() } else { spin() }
                }
                .disabled(spinning)
                .opacity(spinning ? 0.45 : 1)
                if landed, let onStartAudio {
                    SecondaryPillButton(title: "Play in Audio Mode", systemImage: "headphones", action: onStartAudio)
                }
                if landed, let onSpinAgain {
                    Button("Spin again", action: onSpinAgain)
                        .font(.wpSans(13.5, weight: .semibold))
                        .foregroundStyle(WPColor.inkSoft)
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 16)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(WPColor.cream.ignoresSafeArea())
        // The family already tapped "Spin for a Story", so the wheel starts by itself once the sheet is up.
        .task {
            try? await Task.sleep(nanoseconds: 450_000_000)
            if !spinning && !landed { spin() }
        }
        .interactiveDismissDisabled(spinning)
        .onDisappear { spinTask?.cancel() }
        .accessibilityElement(children: .contain)
    }

    // MARK: - Drawing

    private var wheel: some View {
        let colors: [Color] = [WPColor.amberDeep, WPColor.tealDeep, WPColor.carAmber, WPColor.amber]
        return GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)
            let radius = size / 2
            ZStack {
                ForEach(wedges.indices, id: \.self) { index in
                    // Wedge 0 is centered under the pointer at the top when rotation is 0.
                    let start = Double(index) * wedgeAngle - 90 - wedgeAngle / 2
                    Wedge(startDegrees: start, endDegrees: start + wedgeAngle)
                        .fill(colors[index % colors.count])
                    Wedge(startDegrees: start, endDegrees: start + wedgeAngle)
                        .stroke(WPColor.cream, lineWidth: 3)
                    Text(wedges[index].title)
                        .font(.wpSans(11, weight: .bold))
                        .foregroundStyle(WPColor.onAccent)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .frame(width: radius * 0.62)
                        .offset(y: -radius * 0.58)
                        .rotationEffect(.degrees(Double(index) * wedgeAngle))
                }
                Circle().stroke(WPColor.ink.opacity(0.85), lineWidth: 6)
                Circle()
                    .fill(WPColor.cream)
                    .frame(width: radius * 0.28, height: radius * 0.28)
                    .overlay(Circle().stroke(WPColor.ink.opacity(0.85), lineWidth: 4))
                    .overlay(Image(systemName: "star.fill").foregroundStyle(WPColor.amberDeep))
            }
            .frame(width: size, height: size)
            .position(x: geo.size.width / 2, y: geo.size.height / 2)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }

    private var pointer: some View {
        Triangle()
            .fill(WPColor.ink)
            .frame(width: 30, height: 34)
            .shadow(color: .black.opacity(0.25), radius: 2, y: 2)
            .accessibilityHidden(true)
    }

    // MARK: - Spinning

    private func spin() {
        spinning = true
        // Land on a wedge holding the winner, a little off its center so it doesn't look staged.
        let winningWedges = wedges.indices.filter { wedges[$0].id == winner.id }
        let target = winningWedges.randomElement() ?? 0
        let jitter = Double.random(in: -0.3...0.3) * wedgeAngle
        // The wheel turns clockwise; wedge `target` is under the pointer when rotation ≡ -target·angle (mod 360).
        let current = rotation.truncatingRemainder(dividingBy: 360)
        var landing = -Double(target) * wedgeAngle + jitter - current
        while landing < 0 { landing += 360 }
        let start = rotation
        let total = landing + 360 * Double(Int.random(in: 4...5))

        let ticker = UISelectionFeedbackGenerator()
        ticker.prepare()
        let sounds = SpinSounds()
        spinTask = Task { @MainActor in
            let began = Date()
            var lastWedge = Int(floor((start + wedgeAngle / 2) / wedgeAngle))
            while !Task.isCancelled {
                let t = min(1, Date().timeIntervalSince(began) / Self.spinSeconds)
                let eased = 1 - pow(1 - t, 3)            // fast start, long slow finish
                rotation = start + total * eased
                // A click each time a wedge edge passes the pointer.
                let wedge = Int(floor((rotation + wedgeAngle / 2) / wedgeAngle))
                if wedge != lastWedge {
                    lastWedge = wedge
                    sounds.tick()
                    ticker.selectionChanged()
                }
                if t >= 1 { break }
                try? await Task.sleep(nanoseconds: 16_000_000)
            }
            guard !Task.isCancelled else { return }
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            sounds.ding()
            spinning = false
            withAnimation(.spring(duration: 0.5)) { landed = true }
        }
    }
}

/// A pie slice of the wheel, angles in degrees (0 = 3 o'clock, clockwise).
private struct Wedge: Shape {
    var startDegrees: Double
    var endDegrees: Double

    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        var path = Path()
        path.move(to: center)
        path.addArc(center: center, radius: min(rect.width, rect.height) / 2,
                    startAngle: .degrees(startDegrees), endAngle: .degrees(endDegrees), clockwise: false)
        path.closeSubpath()
        return path
    }
}

/// The pointer at the top of the wheel, pointing down.
private struct Triangle: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}

/// The wheel's click and landing chime. A few tick players take turns so fast clicks can overlap.
@MainActor
private final class SpinSounds {
    private var ticks: [AVAudioPlayer] = []
    private var next = 0
    private var dingPlayer: AVAudioPlayer?

    init() {
        // Playback (heard on silent), mixed with whatever else is playing; set only while nothing of ours is talking.
        let session = AVAudioSession.sharedInstance()
        if session.category != .playAndRecord {
            try? session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try? session.setActive(true)
        }
        if let url = Bundle.main.url(forResource: "spin-tick", withExtension: "wav") {
            ticks = (0..<4).compactMap { _ in try? AVAudioPlayer(contentsOf: url) }
            ticks.forEach { $0.volume = 0.8; $0.prepareToPlay() }
        }
        if let url = Bundle.main.url(forResource: "spin-ding", withExtension: "wav") {
            dingPlayer = try? AVAudioPlayer(contentsOf: url)
            dingPlayer?.prepareToPlay()
        }
    }

    func tick() {
        guard !ticks.isEmpty else { return }
        let player = ticks[next % ticks.count]
        next += 1
        player.currentTime = 0
        player.play()
    }

    func ding() {
        dingPlayer?.currentTime = 0
        dingPlayer?.play()
    }
}
