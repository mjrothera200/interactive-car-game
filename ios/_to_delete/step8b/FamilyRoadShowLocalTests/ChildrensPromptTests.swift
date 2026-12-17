import XCTest
@testable import FamilyRoadShow

// MARK: - Children's writing rule in the story prompt
//
// No network and no device needed (the `FamilyRoadShowLocalTests` scheme). They check that the Children's rule appears
// in the Open AI story prompt only for a Children's story (primary or secondary genre), that a romance never survives
// next to it, and that every other story's prompt is unchanged.

final class ChildrensPromptTests: XCTestCase {

    private let marker = "This is a Children's story, written to be read aloud to young listeners"

    private func service() -> OpenAIResponsesStoryTextGenerationService {
        OpenAIResponsesStoryTextGenerationService(client: OpenAIClient(apiKey: "test"))
    }

    private func setup(primary: StoryGenreCategory, subgenre: String? = nil, secondary: [StoryGenreSelection] = [], interest: String? = nil) -> StorySetupContext {
        let rich = StoryRichSetupDetails(
            primaryGenre: StoryGenreSelection(category: primary, subgenre: subgenre),
            secondaryGenres: secondary,
            toneDescriptors: [],
            style: StoryStyle.allCases[0],
            literaryTheme: "Kindness",
            heroArchetype: nil,
            heroMotivation: "",
            heroFlaw: "",
            romanticInterest: interest
        )
        var context = StorySetupContext(theme: .fantasy, tone: .heartwarming, heroName: "Maya", setting: "a garden")
        context.richDetails = rich
        return context
    }

    func testChildrensPrimaryGenreAddsTheRule() {
        let prompt = service().systemPrompt(for: setup(primary: .childrens, subgenre: "Fairy Tale"))
        XCTAssertTrue(prompt.contains(marker))
        XCTAssertTrue(prompt.contains("replace the general-audience rule above"))
        XCTAssertTrue(prompt.contains("Never write: death, serious injury"))
    }

    func testChildrensSecondaryGenreAddsTheRule() {
        let secondary = [StoryGenreSelection(category: .childrens, subgenre: "Animal Fiction")]
        let prompt = service().systemPrompt(for: setup(primary: .fantasy, secondary: secondary))
        XCTAssertTrue(prompt.contains(marker))
    }

    func testOtherGenresAreUnchanged() {
        for category in [StoryGenreCategory.fantasy, .youngAdult, .horror, .romance] {
            let prompt = service().systemPrompt(for: setup(primary: category))
            XCTAssertFalse(prompt.contains(marker), "\(category.rawValue) must not get the Children's rule")
            XCTAssertTrue(prompt.contains("a general audience that includes teen readers"))
        }
    }

    func testRomanceIsLeftOutOfAChildrensStory() {
        let secondary = [StoryGenreSelection(category: .romance, subgenre: nil)]
        let prompt = service().systemPrompt(for: setup(primary: .childrens, secondary: secondary, interest: "Sam"))
        XCTAssertTrue(prompt.contains(marker))
        XCTAssertFalse(prompt.contains("This story is a romance."))
        XCTAssertFalse(prompt.contains("Romantic interest:"))
    }

    func testPlainFlowIsNeverChildrens() {
        let context = StorySetupContext(theme: .fantasy, tone: .heartwarming, heroName: "Maya", setting: "a garden")
        XCTAssertFalse(context.isChildrens)
        XCTAssertFalse(service().systemPrompt(for: context).contains(marker))
    }

    // MARK: - Genre blending

    func testChildrensAllowsOnlyGentleBlends() {
        let childrens = StoryGenreSelection(category: .childrens, subgenre: "Fairy Tale")
        XCTAssertTrue(StoryGenreSelection(category: .fantasy, subgenre: nil).isAllowed(among: [childrens]))
        XCTAssertTrue(StoryGenreSelection(category: .fantasy, subgenre: "Cozy Fantasy").isAllowed(among: [childrens]))
        XCTAssertFalse(StoryGenreSelection(category: .fantasy, subgenre: "Grimdark").isAllowed(among: [childrens]))
        XCTAssertFalse(StoryGenreSelection(category: .horror, subgenre: nil).isAllowed(among: [childrens]))
        XCTAssertFalse(StoryGenreSelection(category: .romance, subgenre: nil).isAllowed(among: [childrens]))
        XCTAssertFalse(StoryGenreSelection(category: .youngAdult, subgenre: nil).isAllowed(among: [childrens]))
        XCTAssertTrue(StoryGenreSelection(category: .childrens, subgenre: "Animal Fiction").isAllowed(among: [childrens]))
    }

    func testChildrensAsSecondaryNeedsAGentlePrimary() {
        let childrens = StoryGenreSelection(category: .childrens, subgenre: nil)
        XCTAssertFalse(childrens.isAllowed(among: [StoryGenreSelection(category: .horror, subgenre: nil)]))
        XCTAssertFalse(childrens.isAllowed(among: [StoryGenreSelection(category: .fantasy, subgenre: "Dark Fantasy")]))
        XCTAssertTrue(childrens.isAllowed(among: [StoryGenreSelection(category: .mystery, subgenre: "Cozy Mystery")]))
    }

    func testBlendsWithoutChildrensAreUnrestricted() {
        let horror = StoryGenreSelection(category: .horror, subgenre: nil)
        XCTAssertTrue(StoryGenreSelection(category: .romance, subgenre: nil).isAllowed(among: [horror]))
    }

    func testEveryBlendSubgenreExists() {
        for category in [StoryGenreCategory.fantasy, .scienceFiction, .mystery, .adventure, .comedy] {
            let gentle = category.subgenres.filter { StoryGenreSelection(category: category, subgenre: $0).suitsChildrensBlend }
            XCTAssertFalse(gentle.isEmpty, "\(category.rawValue) has no gentle subgenre (a name in the list may have a typo)")
        }
    }
}
