import XCTest
@testable import FamilyRoadShow

// MARK: - Audio Mode: the recap voice command and the Welcome Back answer
//
// No microphone, network or device needed (the `FamilyRoadShowLocalTests` scheme). They check how what the reader SAYS is
// understood: the "recap" command on the "What happens next?" screen (with the ways speech recognition tends to hear
// it), that the other commands still mean what they did, the yes or no answer to "Welcome back! Would you like a quick
// recap?" (silence and anything unclear is a no), and that the Help text mentions the recap only when there is one.

final class VoiceCommandRecapTests: XCTestCase {

    // MARK: The recap command

    func testRecapIsRecognisedInTheWaysPeopleAskForIt() {
        for phrase in [
            "recap", "Recap", "recap please", "give me a recap", "can I get a recap", "re cap", "re-cap", "wreck cap",
            "story so far", "the story so far", "what's the story so far", "catch me up", "remind me", "remind me what happened",
            "what happened", "what happened so far", "summary", "summarize the story", "where are we", "what did I miss"
        ] {
            XCTAssertEqual(VoiceCommandParser.parse(phrase), .recap, "\"\(phrase)\" should ask for the recap")
        }
    }

    func testTheOtherCommandsKeepTheirMeaning() {
        XCTAssertEqual(VoiceCommandParser.parse("help"), .help)
        XCTAssertEqual(VoiceCommandParser.parse("option two"), .chooseOption(2))
        XCTAssertEqual(VoiceCommandParser.parse("1"), .chooseOption(1))
        XCTAssertEqual(VoiceCommandParser.parse("listen to the options again"), .repeatOptions)
        XCTAssertEqual(VoiceCommandParser.parse("play it again"), .playAgain)
        XCTAssertEqual(VoiceCommandParser.parse("play the whole story from the beginning"), .playStoryFromBeginning)
        XCTAssertEqual(VoiceCommandParser.parse("play the chapter again from the beginning"), .playChapterFromBeginning)
        XCTAssertEqual(VoiceCommandParser.parse("pause it here and come back later"), .pause)
        XCTAssertEqual(VoiceCommandParser.parse("end the story"), .endStory)
        XCTAssertEqual(VoiceCommandParser.parse("wrap it up"), .endStory, "\"wrap it up\" is the ending, not a recap")
        XCTAssertEqual(VoiceCommandParser.parse("and the story"), .endStory)
        XCTAssertEqual(VoiceCommandParser.parse("the dragon eats the moon"), .unrecognized)
        XCTAssertEqual(VoiceCommandParser.parse(""), .unrecognized)
    }

    // MARK: The Welcome Back answer

    func testSayingYesToTheOfferIsAYes() {
        for phrase in ["yes", "Yes", "yes please", "yeah", "yep", "sure", "okay", "ok", "please", "go ahead", "recap", "a recap please",
                       "that would be great, yes", "absolutely", "hear it", "remind me"] {
            XCTAssertEqual(VoiceCommandParser.parseAnswer(phrase), .yes, "\"\(phrase)\" should be a yes")
        }
    }

    func testNoSkippingSilenceAndMumblingAreAllANo() {
        for phrase in ["no", "No", "no thanks", "no thank you", "nope", "nah", "not now", "skip", "skip it", "don't", "I don't want one",
                       "no thanks, maybe later", "continue", "", "   ", "hmm", "the dragon eats the moon"] {
            XCTAssertEqual(VoiceCommandParser.parseAnswer(phrase), .no, "\"\(phrase)\" should be a no")
        }
    }

    func testANoAnywhereBeatsAYes() {
        XCTAssertEqual(VoiceCommandParser.parseAnswer("yes, no, actually skip it"), .no)
        XCTAssertEqual(VoiceCommandParser.parseAnswer("sure not now"), .no)
    }

    // MARK: The spoken prompts

    func testTheNewPromptsSayWhatTheDesignSays() {
        XCTAssertEqual(StandardVoicePrompt.welcomeBack.text, "Welcome back! Would you like a quick recap?")
        XCTAssertEqual(StandardVoicePrompt.okRecap.text, "OK, here's the story so far.")
        XCTAssertEqual(StandardVoicePrompt.okJustAMoment.text, "OK, just a moment.")
        XCTAssertFalse(StandardVoicePrompt.noRecapYet.text.isEmpty)
    }

    func testHelpMentionsTheRecapOnlyInTheVersionForStoriesThatHaveOne() {
        XCTAssertFalse(StandardVoicePrompt.help.text.contains("Recap"))
        XCTAssertTrue(StandardVoicePrompt.helpWithRecap.text.contains("Say Recap, to hear the story so far."))
        // Everything else in Help is the same, and the recap line comes before "End the Story".
        let withRecap = StandardVoicePrompt.helpWithRecap.text
        XCTAssertTrue(withRecap.contains("Play the Whole Story from the Beginning."))
        let recapAt = withRecap.range(of: "Say Recap")!.lowerBound
        let endAt = withRecap.range(of: "End the Story")!.lowerBound
        XCTAssertLessThan(recapAt, endAt)
    }

    func testTheRecapPromptsAreRenderedAheadWithTheOthers() {
        let texts = StandardVoicePrompt.allTexts
        for prompt in [StandardVoicePrompt.welcomeBack, .okRecap, .okJustAMoment, .helpWithRecap, .noRecapYet] {
            XCTAssertTrue(texts.contains(prompt.text), "\(prompt.rawValue) should be pre-rendered")
        }
        XCTAssertEqual(StandardVoicePrompt.matching("Welcome back! Would you like a quick recap?"), .welcomeBack)
        XCTAssertEqual(Set(StandardVoicePrompt.allCases.map(\.rawValue)).count, StandardVoicePrompt.allCases.count, "each prompt has its own file name")
    }
}
