import Foundation

/// One point in the "Richer Storytelling" pitch — what makes Short Stories
/// and Novelettes better than free Microfiction, beyond just being longer.
struct RicherStorytellingPoint: Identifiable {
    let id = UUID()
    let systemImage: String
    let title: String
    let detail: String
}

/// The single source for the "Richer Storytelling" marketing copy, so the
/// upgrade carousel (`NewStoryTypePickerView`) and the full paywall
/// (`UpgradePlansView`) can't drift apart. The same wording is used on the
/// website (website/wanderstory/index.html) — change both together.
///
/// This pitch applies to Short Stories and Novelettes (the OpenAI-written
/// types). It is deliberately NOT used on the Cover Art Only pitch.
enum RicherStorytelling {
    static let heading = "Richer Storytelling"

    static let summary = "Short Stories and Long Stories aren't just longer. They're written with deeper craft, so the people, their choices, and the ending all matter."

    static let points: [RicherStorytellingPoint] = [
        RicherStorytellingPoint(
            systemImage: "theatermasks.fill",
            title: "Richer Character Development",
            detail: "Characters have personalities, motivations, flaws, relationships, and meaningful arcs."
        ),
        RicherStorytellingPoint(
            systemImage: "wind",
            title: "Stronger Story Flow",
            detail: "Every scene moves the story forward and creates momentum toward what comes next."
        ),
        RicherStorytellingPoint(
            systemImage: "arrow.triangle.branch",
            title: "Cause-and-Effect Storytelling",
            detail: "Characters' decisions create consequences, and those consequences shape the next stage of the story."
        ),
        RicherStorytellingPoint(
            systemImage: "bolt.fill",
            title: "Character-Driven Conflict",
            detail: "External challenges force characters to confront internal conflicts, beliefs, and weaknesses."
        ),
        RicherStorytellingPoint(
            systemImage: "checkmark.seal.fill",
            title: "Satisfying Story Payoffs",
            detail: "Earlier details, choices, and relationships come together naturally in a meaningful ending."
        ),
    ]

    /// The same points as carousel slides, in order.
    static var slides: [UpgradeCarouselSlide] {
        points.map { UpgradeCarouselSlide(systemImage: $0.systemImage, title: $0.title, detail: $0.detail) }
    }
}
