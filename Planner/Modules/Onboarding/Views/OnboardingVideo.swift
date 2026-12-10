//
//  OnboardingVideo.swift
//  Planner
//
//  Created by Alex Green on 12/7/26.
//

import AVFoundation
import SwiftUI
import UIKit

/// Plays an onboarding demo video on a seamless, muted loop while `isPlaying`.
/// Note: Each video's last frame matches its first, so the loop has no visible seam.
struct OnboardingVideoView: UIViewRepresentable {
    let video: Video
    let isPlaying: Bool

    func makeUIView(context _: Context) -> PlayerView {
        let view = PlayerView()
        view.load(video)
        return view
    }

    func updateUIView(_ view: PlayerView, context _: Context) {
        view.setPlaying(isPlaying)
    }

    static func dismantleUIView(_ view: PlayerView, coordinator _: ()) {
        view.stop()
    }
}

// MARK: - Video

extension OnboardingVideoView {
    /// A bundled demo video, named after its file in `Onboarding/Videos/`.
    enum Video: String {
        case calendar = "OnboardingCalendar"
        case contacts = "OnboardingContacts"
        case location = "OnboardingLocation"

        /// Width over height, shared by every video.
        /// Note: The videos are the top 80% of the screen, so the fade never hides anything that matters.
        static let aspectRatio: CGFloat = 990 / 1720
    }
}

// MARK: - Player View

extension OnboardingVideoView {
    final class PlayerView: UIView {
        override static var layerClass: AnyClass {
            AVPlayerLayer.self
        }

        private let player = AVQueuePlayer()

        private var looper: AVPlayerLooper?

        private var isPlaying = false

        private var playerLayer: AVPlayerLayer {
            // Note: Always succeeds, since `layerClass` is `AVPlayerLayer`.
            layer as! AVPlayerLayer
        }

        func load(_ video: Video) {
            guard
                let url = Bundle.main.url(
                    forResource: video.rawValue,
                    withExtension: "mp4"
                )
            else {
                assertionFailure(
                    "ERROR OnboardingVideoView: Missing \(video.rawValue).mp4"
                )
                return
            }

            player.isMuted = true
            player.preventsDisplaySleepDuringVideoPlayback = false

            looper = AVPlayerLooper(
                player: player,
                templateItem: AVPlayerItem(url: url)
            )

            playerLayer.player = player
            playerLayer.videoGravity = .resizeAspectFill
        }

        func setPlaying(_ playing: Bool) {
            guard playing != isPlaying else { return }

            isPlaying = playing

            if playing {
                // Start from the beginning each time the screen opens.
                player.seek(to: .zero)
                player.play()
            } else {
                player.pause()
            }
        }

        func stop() {
            player.pause()
            looper?.disableLooping()
            looper = nil
        }
    }
}
