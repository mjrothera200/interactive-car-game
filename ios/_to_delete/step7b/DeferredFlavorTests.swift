import XCTest
@testable import FamilyRoadShow

// MARK: - Flavor lists asked just before part 2 (every genre)
//
// These lists are asked from the model before part 2 instead of at the opening (`TemplateFlavorLists.deferredKinds`). They need no model
// and no device: run them on the simulator or the device (the `FamilyRoadShowLocalTests` scheme).
//
// 1. Sentinel: the deferred lists are filled with marker phrases and a story is made; the marker must not appear in anything written
//    before part 2 (the case made at the start, the text of part 1, the choices offered for part 2). It is the runtime twin of
//    `ios/Scripts/check_deferred_flavor.py`, which reads the template files.
// 2. Refill: `refillDeferredFlavor` replaces only the deferred lists, keeps a phrase that already stands in the story in its place,
//    leaves the opening's lists alone, and changes nothing when the model gave nothing.

@MainActor
final class DeferredFlavorTests: XCTestCase {

    static let marker = "zzsentinelzz"
    static let genres = ["mystery", "romance", "horror", "fantasy", "scifi", "adventure"]

    /// Marker phrases for every deferred list of a genre. Each phrase has its own first and last word, so no near-duplicate rule drops one.
    private func sentinelFlavor(genre: String) -> TemplateFlavor {
        var flavor = TemplateFlavor()
        for kind in TemplateFlavorLists.deferredKinds(genre: genre) {
            let phrases = (1...(kind.needed + 3)).map { "\(Self.marker)\(kind.valuePrefix)\($0) \(Self.marker)end\($0)" }
            flavor.set(phrases, for: kind)
        }
        return flavor
    }

    private func makeState(genre: String, flavor: TemplateFlavor?) -> TemplateStoryState {
        let library = TemplateLibrary.shared
        switch genre {
        case "mystery":
            return TemplateStoryState.newMystery(hero: "Matt, a detective", heroGender: "man", namePool: [], excluding: [],
                                                 templateSet: min(max(AppConfig.localTemplateSet, 1), 3), library: library,
                                                 suggestedFlavor: flavor, era: nil)
        case "romance":
            return TemplateStoryState.newRomance(hero: "Clare, a baker", heroGender: "woman", namePool: [], excluding: [],
                                                 library: library, suggestedFlavor: flavor, era: nil)
        case "fantasy":
            return TemplateStoryState.newFantasy(hero: "Strider, a ranger", heroGender: "man", heroOccupation: "ranger", namePool: [], excluding: [],
                                                 library: library, suggestedFlavor: flavor, era: nil)
        default:
            return TemplateStoryState.newScifi(hero: "Marcus, a knight", heroGender: "man", heroOccupation: "knight", namePool: [], excluding: [],
                                               library: library, suggestedFlavor: flavor, era: nil, settingText: "A seaside town", genre: genre)
        }
    }

    private let setting = "A quiet town by the sea, in 1938"

    // MARK: 1. Nothing deferred is used before part 2

    func testDeferredListsAreNotUsedBeforePartTwo() async throws {
        let library = TemplateLibrary.shared
        XCTAssertTrue(library.isUsable, "The template files did not load.")
        for genre in Self.genres {
            for round in 1...25 {
                var state = makeState(genre: genre, flavor: sentinelFlavor(genre: genre))
                // Sanity: the marker really is in the lists, so the checks below can fail.
                let drawn = TemplateFlavorLists.deferredKinds(genre: genre).flatMap { state.mystery.flavor?.list(for: $0) ?? [] }
                XCTAssertTrue(drawn.contains { $0.contains(Self.marker) }, "\(genre) \(round): the marker phrases were not drawn")

                // (a) Everything decided when the story was made (traits, habits, callbacks, places, clues ...), apart from the lists themselves.
                var withoutLists = state
                withoutLists.mystery.flavor = nil
                let json = String(data: try JSONEncoder().encode(withoutLists), encoding: .utf8) ?? ""
                XCTAssertFalse(json.contains(Self.marker), "\(genre) \(round): a deferred list is used by something written when the story is made")

                // (b) Part 1, written from code only.
                guard let part = library.part(number: 1, inSet: state.templateSet) else { XCTFail("\(genre): no part 1"); continue }
                let values = state.values(setting: setting, partsWritten: 0, idea: nil, library: library)
                let renderer = TemplateRenderer(library: library, values: values, fill: { _ in nil }, modelValueNames: [], modelPhrases: [])
                let rendered = await renderer.render(part)
                XCTAssertFalse(rendered.text.contains(Self.marker), "\(genre) \(round): part 1 uses a deferred list")

                // (c) The choices shown for part 2.
                for form in state.ideaForms(forPart: 2, library: library, setting: setting) {
                    XCTAssertFalse(form.present.contains(Self.marker), "\(genre) \(round): a choice for part 2 uses a deferred list: \(form.present)")
                }
                state.deferredFlavor = nil
            }
        }
    }

    // MARK: 2. The refill

    func testDeferredKindsBelongToTheirGenre() {
        for genre in Self.genres {
            let kinds = TemplateFlavorLists.deferredKinds(genre: genre)
            XCTAssertFalse(kinds.isEmpty, "\(genre) has no deferred lists")
            for kind in kinds { XCTAssertTrue(kind.appliesTo(genre: genre), "\(kind.heading) is not a \(genre) list") }
        }
    }

    /// The lists each genre prints in part 1 (or feeds into the mentor's habit and the ordinary-day line) must never be deferred.
    func testListsUsedByPartOneAreNeverDeferred() {
        let neverDeferred: [String: [TemplateFlavorLists.Kind]] = [
            "fantasy": [.clothes, .food, .tasks, .plants, .animals, .greetings, .magicalItems, .wayside, .ruins, .creatures],
            "scifi": [.clothes, .food, .tasks, .greetings, .gadget, .sky, .vehicle],
            "adventure": [.clothes, .food, .tasks, .plants, .animals, .greetings, .gear, .wonder, .legend, .local],
        ]
        for (genre, kinds) in neverDeferred {
            let deferred = Set(TemplateFlavorLists.deferredKinds(genre: genre))
            for kind in kinds { XCTAssertFalse(deferred.contains(kind), "\(genre): \(kind.heading) is used before part 2 and must be asked at the opening") }
        }
    }

    func testRefillKeepsPhrasesAlreadyInTheStory() throws {
        for genre in Self.genres {
            for round in 1...15 {
                var state = makeState(genre: genre, flavor: nil)
                let kinds = TemplateFlavorLists.deferredKinds(genre: genre)
                let before = try XCTUnwrap(state.mystery.flavor)
                // The first phrase of the first deferred list "was printed" in part 1.
                let printedKind = kinds[0]
                let printed = try XCTUnwrap(before.list(for: printedKind).first)
                let storyText = "Earlier in the story: \(printed)."

                state.refillDeferredFlavor(from: sentinelFlavor(genre: genre), kinds: kinds, storyText: storyText, era: nil)
                let after = try XCTUnwrap(state.mystery.flavor)

                XCTAssertEqual(after.list(for: printedKind).first, printed, "\(genre) \(round): a phrase already in the story moved or changed")
                for kind in TemplateFlavorLists.Kind.allCases where kind.appliesTo(genre: genre) && !kinds.contains(kind) {
                    XCTAssertEqual(after.list(for: kind), before.list(for: kind), "\(genre) \(round): the opening's list \(kind.heading) changed")
                }
                for kind in kinds {
                    let list = after.list(for: kind)
                    XCTAssertEqual(list.count, kind.needed, "\(genre) \(round): \(kind.heading) has the wrong number of phrases")
                    XCTAssertEqual(Set(list.map { $0.lowercased() }).count, list.count, "\(genre) \(round): \(kind.heading) repeats a phrase")
                }
                // The unprinted phrases of the first list and every phrase of the other deferred lists now come from the model.
                XCTAssertTrue(after.list(for: kinds[1]).contains { $0.contains(Self.marker) }, "\(genre) \(round): the model's phrases were not used")
                XCTAssertFalse(after.fromModel.isEmpty, "\(genre) \(round): the model's phrases are not marked as the model's")
            }
        }
    }

    func testRefillWithNothingFromTheModelChangesNothing() throws {
        for genre in Self.genres {
            var state = makeState(genre: genre, flavor: nil)
            let before = try XCTUnwrap(state.mystery.flavor)
            state.refillDeferredFlavor(from: TemplateFlavor(), kinds: TemplateFlavorLists.deferredKinds(genre: genre), storyText: "", era: nil)
            XCTAssertEqual(state.mystery.flavor, before, "\(genre): an empty answer from the model changed the lists")
        }
    }

    // MARK: 3. A mix-up line with pronouns (found in the first Romance markup)

    /// "how much {hero.he} meant to {partner.him}" came out as "how much  meant to ," because the mix-up lines were written before the
    /// he / him forms existed as values. Every Romance mix-up written at the start of a story must have no blank where a pronoun stands.
    func testRomanceMixUpHasNoBlankPronouns() throws {
        for round in 1...60 {
            let state = makeState(genre: "romance", flavor: nil)
            let thread = try XCTUnwrap(state.mystery.romance, "round \(round): no mix-up")
            let texts = [thread.plan, thread.incident, thread.belief, thread.truth, thread.proof ?? ""] + thread.cues + thread.misreads + thread.reals
            for text in texts {
                XCTAssertFalse(text.contains("  "), "round \(round): a blank in the mix-up line: \(text)")
                XCTAssertFalse(text.contains(" ,"), "round \(round): a blank before a comma: \(text)")
                XCTAssertFalse(text.contains(" ."), "round \(round): a blank before a full stop: \(text)")
            }
        }
    }
    // MARK: 4. An animal cut off before its noun (found in the first Fantasy markup)

    /// "most days were spent smoothing wood with a feather, with a slow for company": the model's "A slow" or "A silent" (the start of
    /// "A slow, grey tortoise") was kept as an animal. A one-word animal must be one we know; longer phrases are not affected.
    func testCutOffAnimalPhrasesAreRejected() {
        let reply = "1. A silent\n2. A slow\n3. A heron\n4. A quiet owl\n5. A rough brown badger\n6. Foxes\n7. A nervous\n8. A stray cat"
        let checked = TemplateFlavorLists.validate(reply: reply, kind: .animals, hero: "Strider", cast: [], era: nil, genre: "fantasy")
        let accepted = checked.accepted.map { $0.lowercased() }
        for bad in ["a silent", "a slow", "a nervous"] { XCTAssertFalse(accepted.contains(bad), "\(bad) must be rejected, got \(accepted)") }
        for good in ["a heron", "a quiet owl", "a rough brown badger", "a stray cat"] { XCTAssertTrue(accepted.contains(good), "\(good) must be accepted, got \(accepted)") }
    }

    // MARK: 5. A natural wonder with a verb in it (found in the Adventure markup)

    /// "Far off, a majestic rock arch displays shadows could be seen" and "the deep blue lake reflects light stood in the distance": the template
    /// puts its own verb after the wonder, so a phrase that already has one breaks the sentence.
    func testNaturalWondersWithAVerbAreRejected() {
        let reply = "1. A majestic rock arch displays shadows\n2. The deep blue lake reflects light\n3. A winding river flows gently\n4. A tall waterfall\n5. A high rock arch\n6. A shimmering cascade of water falls"
        let checked = TemplateFlavorLists.validate(reply: reply, kind: .wonder, hero: "Dr. Tim", cast: [], era: nil, genre: "adventure")
        let accepted = checked.accepted.map { $0.lowercased() }
        for bad in ["a majestic rock arch displays shadows", "the deep blue lake reflects light", "a winding river flows gently"] {
            XCTAssertFalse(accepted.contains(bad), "\(bad) must be rejected, got \(accepted)")
        }
        for good in ["a tall waterfall", "a high rock arch"] { XCTAssertTrue(accepted.contains(good), "\(good) must be accepted, got \(accepted)") }
    }
}
