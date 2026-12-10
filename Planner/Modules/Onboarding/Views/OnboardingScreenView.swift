//
//  OnboardingScreenView.swift
//  Planner
//
//  Created by Alex Green on 7/10/26.
//

import SwiftUI

/// The shared onboarding layout: media fading out across the top, with the title, message and action
/// button below.
/// Note: The action button is the only way forward, so each access must be chosen to continue.
struct OnboardingScreenView<Media: View>: View {
    private let isActive: Bool
    private let title: String
    private let message: String
    private let buttonLabel: String
    private let isVideo: Bool
    private let openNextScreen: () -> Void
    /// Builds the media, given whether a video should be playing.
    @ViewBuilder private let media: (Bool) -> Media

    init(
        isActive: Bool,
        title: String,
        message: String,
        buttonLabel: String,
        openNextScreen: @escaping () -> Void,
        @ViewBuilder media: @escaping () -> Media
    ) {
        self.isActive = isActive
        self.title = title
        self.message = message
        self.buttonLabel = buttonLabel
        self.isVideo = false
        self.openNextScreen = openNextScreen
        self.media = { _ in media() }
    }

    /// Where the media starts fading out, as a fraction of the space above the text.
    private let FADE_START: CGFloat = 0.8

    /// The least of a video's height that must fit above the text before it shrinks to fit.
    private let MIN_VISIBLE_VIDEO_FRACTION: CGFloat = 0.85

    @State private var isButtonVisible: Bool = false

    @State private var isVideoVisible: Bool = false

    /// Only true once the video has fully faded in, so it starts from its first frame on screen.
    @State private var isVideoPlaying: Bool = false

    /// The top of the title, in screen coordinates. The media fades out just above it.
    @State private var textTop: CGFloat? = nil

    // MARK: - Body

    var body: some View {
        ZStack(alignment: .top) {
            mediaLayer
            content
        }

        // MARK: Reveal the button and video together, once the title has had a moment.

        .task(id: isActive) {
            guard isActive, !isButtonVisible else { return }

            try? await Task.sleep(for: .seconds(0.6))
            guard !Task.isCancelled else { return }

            withAnimation(.smooth) {
                isButtonVisible = true
                isVideoVisible = true
            } completion: {
                // Play only once fully visible, so the video starts from its first frame on screen.
                isVideoPlaying = isVideo
            }
        }
    }

    // MARK: - View Builders

    private var mediaLayer: some View {
        GeometryReader { proxy in
            let screenSize = proxy.size
            let availableHeight = (textTop ?? screenSize.height * 0.7) - 16
            let videoSize = videoSize(
                screenWidth: screenSize.width,
                availableHeight: availableHeight
            )
            let isInset = videoSize.width < screenSize.width

            // Videos keep their full height and are cut off at the text, so they stay top aligned.
            media(isActive && isVideoPlaying)
                .frame(
                    width: isVideo ? videoSize.width : screenSize.width,
                    height: isVideo ? videoSize.height : availableHeight
                )
                .frame(height: availableHeight, alignment: .top)
                .clipped()
                .mask(verticalFade)
                .mask {
                    if isVideo && isInset {
                        horizontalFade
                    } else {
                        Color.black
                    }
                }
                .frame(maxWidth: .infinity)
                .opacity(isVideo && !isVideoVisible ? 0 : 1)
        }
        .ignoresSafeArea()
    }

    private var content: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)

            VStack(spacing: 12) {
                Text(title)
                    .font(
                        .system(size: 30, weight: .heavy, design: .rounded)
                    )

                Text(message)
                    .font(.system(size: 16, design: .rounded))
                    .foregroundStyle(Color.secondary)
            }
            .multilineTextAlignment(.center)
            .padding(.bottom, 40)
            .onGeometryChange(for: CGFloat.self) { proxy in
                proxy.frame(in: .global).minY
            } action: { minY in
                textTop = minY
            }

            OnboardingActionButtonView(
                buttonLabel: buttonLabel,
                hideButton: !isButtonVisible,
                onTap: openNextScreen
            )
        }
        .padding(.horizontal, 32)
        .padding(.bottom, 8)
    }

    private var verticalFade: some View {
        LinearGradient(
            stops: [
                .init(color: .black, location: 0),
                .init(color: .black, location: FADE_START),
                .init(color: .clear, location: 1),
            ],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    /// Softens the sides of a video that is narrower than the screen.
    private var horizontalFade: some View {
        LinearGradient(
            stops: [
                .init(color: .clear, location: 0),
                .init(color: .black, location: 0.08),
                .init(color: .black, location: 0.92),
                .init(color: .clear, location: 1),
            ],
            startPoint: .leading,
            endPoint: .trailing
        )
    }

    // MARK: - Functions

    /// Videos fill the screen's width, unless too little of them would fit above the text, as on
    /// short screens. Then they shrink until enough fits.
    private func videoSize(
        screenWidth: CGFloat,
        availableHeight: CGFloat
    ) -> CGSize {
        let aspectRatio = OnboardingVideoView.Video.aspectRatio
        let height = min(
            screenWidth / aspectRatio,
            availableHeight / MIN_VISIBLE_VIDEO_FRACTION
        )

        return CGSize(width: height * aspectRatio, height: height)
    }
}

// MARK: - Extension Helpers

extension OnboardingScreenView where Media == OnboardingVideoView {
    /// A screen showing a looping demo video. It fades in with the action button, then plays while
    /// the screen is on display.
    init(
        isActive: Bool,
        video: OnboardingVideoView.Video,
        title: String,
        message: String,
        buttonLabel: String,
        openNextScreen: @escaping () -> Void
    ) {
        self.isActive = isActive
        self.title = title
        self.message = message
        self.buttonLabel = buttonLabel
        self.isVideo = true
        self.openNextScreen = openNextScreen
        self.media = { isPlaying in
            OnboardingVideoView(video: video, isPlaying: isPlaying)
        }
    }
}
