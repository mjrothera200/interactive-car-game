import SwiftUI
import UIKit

/// One page of an upgrade carousel: the layout for a `UpgradeCarouselSlide` (icon and text, two sample covers, a
/// screenshot, or a tilted genre cover). Shared by the upgrade sheet (`UpgradeCarouselSheet`) and the "while we make
/// your Mini Story" waiting screens (`ShortStoryPitchCarousel`), so a slide looks the same wherever it is shown.
struct UpgradeSlideCard: View {
    let slide: UpgradeCarouselSlide

    var body: some View {
        slideCard(slide)
    }

    /// Tints the page-dot indicator to match the app's own palette. `UIPageControl.appearance()` is shared by every
    /// paged `TabView` in the app, and every one of them is one of these carousels.
    static func styleCarouselDots() {
        UIPageControl.appearance().currentPageIndicatorTintColor = UIColor(WPColor.amberDeep)
        UIPageControl.appearance().pageIndicatorTintColor = UIColor(WPColor.line)
    }

    @ViewBuilder
    private func slideCard(_ slide: UpgradeCarouselSlide) -> some View {
        if let coverImageName = slide.coverImageName {
            coverShowcaseSlide(slide, coverImageName)
        } else if slide.sampleImageNames.count == 2 {
            sampleShowcaseSlide(slide)
        } else if let screenshotImageName = slide.screenshotImageName {
            screenshotShowcaseSlide(slide, screenshotImageName)
        } else {
            VStack(spacing: 14) {
                Image(systemName: slide.systemImage)
                    .font(.system(size: 30, weight: .semibold))
                    .foregroundStyle(WPColor.amberDeep)
                    .frame(width: 68, height: 68)
                    .background(WPColor.amberTint, in: Circle())
                Text(slide.title)
                    .font(.wpSerif(18, weight: .semibold))
                    .foregroundStyle(WPColor.ink)
                    .multilineTextAlignment(.center)
                Text(slide.detail)
                    .font(.wpSans(12.5))
                    .foregroundStyle(WPColor.inkSoft)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 36)
            .padding(.bottom, 24)
        }
    }

    /// The Cover Art carousel's first slide — Matt's own layout call:
    /// copy on the left, two real sample covers fanned out on the right
    /// instead of a generic icon, so the pitch shows rather than just
    /// tells. The two thumbnails overlap slightly and tilt opposite
    /// directions for a tossed-photos feel.
    private func sampleShowcaseSlide(_ slide: UpgradeCarouselSlide) -> some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                Text(slide.title)
                    .font(.wpSerif(18, weight: .semibold))
                    .foregroundStyle(WPColor.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Text(slide.detail)
                    .font(.wpSans(12.5))
                    .foregroundStyle(WPColor.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            ZStack {
                sampleCoverThumbnail(slide.sampleImageNames[0])
                    .rotationEffect(.degrees(-13))
                    .offset(x: -20)
                sampleCoverThumbnail(slide.sampleImageNames[1])
                    .rotationEffect(.degrees(13))
                    .offset(x: 20)
            }
            .frame(width: 160, height: 195)
        }
        .padding(.leading, 28)
        .padding(.trailing, 20)
        .padding(.bottom, 12)
    }

    /// The Short Story / Long Story slides: copy on the left, one genre
    /// cover on the right turned a few degrees left or right. The
    /// image's aspect ratio is kept (`.fit`) so no cover art is cropped,
    /// and the frame is a little larger than the image so the rotated
    /// corners and shadow aren't clipped by the carousel page.
    private func coverShowcaseSlide(_ slide: UpgradeCarouselSlide, _ assetName: String) -> some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 8) {
                Image(systemName: slide.systemImage)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(WPColor.amberDeep)
                    .frame(width: 44, height: 44)
                    .background(WPColor.amberTint, in: Circle())
                    .accessibilityHidden(true)
                Text(slide.title)
                    .font(.wpSerif(18, weight: .semibold))
                    .foregroundStyle(WPColor.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Text(slide.detail)
                    .font(.wpSans(12.5))
                    .foregroundStyle(WPColor.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Image(assetName)
                .resizable()
                .aspectRatio(894.0 / 1166.0, contentMode: .fit)
                .frame(width: 140)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(WPColor.line, lineWidth: 1))
                .shadow(color: .black.opacity(0.25), radius: 9, y: 5)
                .rotationEffect(.degrees(slide.coverTilt))
                .frame(width: 168, height: 220)
        }
        .padding(.leading, 28)
        .padding(.trailing, 14)
        .padding(.bottom, 12)
        .accessibilityElement(children: .combine)
    }

    private func sampleCoverThumbnail(_ assetName: String) -> some View {
        Image(assetName)
            .resizable()
            .aspectRatio(2.0 / 3.0, contentMode: .fill)
            .frame(width: 104, height: 156)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(WPColor.line, lineWidth: 1))
            .shadow(color: .black.opacity(0.25), radius: 9, y: 5)
    }

    /// The other three Cover Art slides — same side-by-side shape as
    /// `sampleShowcaseSlide` above (Matt's own call: all four slides
    /// should match), just with ONE real app screenshot (the title
    /// suggestion, the library grid, Audio Mode's Now Playing screen) in
    /// place of the two tilted covers. `.fit` (not `.fill`, per
    /// `sampleCoverThumbnail` above) so nothing in the actual screenshot
    /// gets cropped off, since these aren't all the same shape the way
    /// cover art always is.
    private func screenshotShowcaseSlide(_ slide: UpgradeCarouselSlide, _ assetName: String) -> some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                Text(slide.title)
                    .font(.wpSerif(18, weight: .semibold))
                    .foregroundStyle(WPColor.ink)
                    .fixedSize(horizontal: false, vertical: true)
                Text(slide.detail)
                    .font(.wpSans(12.5))
                    .foregroundStyle(WPColor.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            screenshotThumbnail(assetName)
                .frame(width: 160, height: 195)
        }
        .padding(.leading, 28)
        .padding(.trailing, 20)
        .padding(.bottom, 12)
    }

    private func screenshotThumbnail(_ assetName: String) -> some View {
        Image(assetName)
            .resizable()
            .aspectRatio(contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(WPColor.line, lineWidth: 1))
            .shadow(color: .black.opacity(0.2), radius: 7, y: 4)
    }
}
