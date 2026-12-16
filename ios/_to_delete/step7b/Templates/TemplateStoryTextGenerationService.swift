import Foundation

// MARK: - Mode 2 story service ("Advanced Templating")
//
// Writes the free-tier Mini Story for the genres that have templates (Mystery so
// far) from five templates: code owns the plot, the model only finishes single
// sentences (see `TemplateSlotFiller`). Everything it does not handle -- other
// genres, a story that was started in Mode 1, and starting a new chapter -- goes
// to `fallback`, the Mode 1 (prompt-driven) service.
//
// The reader's choices: after each part the three choices are code-written
// (`TemplateStoryState.ideaForms`), so the plot can only branch three ways. Text
// that is not one of the three (the audio mode's spoken idea) is matched to the
// nearest one.

struct TemplateStoryTextGenerationService: StoryTextGenerationService {
    /// Handles everything this service does not.
    let fallback: StoryTextGenerationService

    var modelName: String { fallback.modelName }

    private static let logTag = "[FamilyRoadShow/TEMPLATES]"

    /// Parts the reader picks a branch for before the ending (parts 2 to 4).
    private static let firstChoicePart = 2
    private static let lastChoicePart = 4
    private static let endingPart = 5

    // MARK: - Which stories this handles

    private func handles(_ setup: StorySetupContext) -> Bool {
        guard setup.richDetails == nil, TemplateLibrary.shared.isUsable else { return false }
        switch setup.theme {
        case .mystery: return true
        case .romance: return TemplateLibrary.shared.isRomanceUsable
        case .fantasy: return TemplateLibrary.shared.isFantasyUsable
        case .sciFi: return TemplateLibrary.shared.isScifiUsable
        case .adventure: return TemplateLibrary.shared.isAdventureUsable
        case .horror: return TemplateLibrary.shared.isHorrorUsable
        }
    }

    /// The Setting box split into place, timeframe and detail (see `SettingInput`).
    private func settingInput(of session: StoryGenerationSession) -> SettingInput {
        SettingInput(LocalLLMGuard.cleanedInput(session.setup.setting, maxLength: LocalLLMGuard.maxSettingLength))
    }

    /// The place and time as one phrase that follows "in": "Chicago, in 1938", "the English Countryside,
    /// in Medieval Times". Used wherever the story text or a prompt says where and when it happens.
    private func settingText(of session: StoryGenerationSession) -> String {
        let cleaned = LocalLLMGuard.cleanedInput(session.setup.setting, maxLength: LocalLLMGuard.maxSettingLength)
        let form = SettingInput(cleaned).sentenceForm
        return form.isEmpty ? cleaned : form
    }

    private func screenSetup(_ session: StoryGenerationSession) throws {
        for text in [session.setup.heroName, session.setup.setting] {
            if LocalLLMGuard.screenInput(LocalLLMGuard.cleanedInput(text, maxLength: LocalLLMGuard.maxSettingLength)) != nil {
                throw LocalLLMGuard.blockedError(LocalLLMGuard.blockedSetupMessage)
            }
        }
        // A Romance cannot involve a minor: the genre is the romance, so any minor word in the hero,
        // the romantic interest or the setting is enough.
        if session.setup.theme == .romance,
           LocalLLMGuard.screenRomanceSetup([session.setup.heroName, session.setup.setting, session.setup.loveInterest ?? ""]) != nil {
            print("\(Self.logTag) guard: romance with a minor blocked.")
            throw LocalLLMGuard.blockedError(LocalLLMGuard.blockedRomanceMinorsMessage)
        }
    }

    private func screenedIdea(_ idea: String, session: StoryGenerationSession) throws -> String {
        try screenSetup(session)
        let cleaned = LocalLLMGuard.cleanedInput(idea, maxLength: LocalLLMGuard.maxIdeaLength)
        if LocalLLMGuard.screenInput(cleaned) != nil {
            throw LocalLLMGuard.blockedError(LocalLLMGuard.blockedIdeaMessage)
        }
        return cleaned
    }

    // MARK: - StoryTextGenerationService

    func generateOpening(session: StoryGenerationSession) async throws -> GeneratedFragment {
        guard handles(session.setup) else { return try await fallback.generateOpening(session: session) }
        if session.setup.theme == .romance { return try await generateRomanceOpening(session: session) }
        if session.setup.theme == .fantasy { return try await generateFantasyOpening(session: session) }
        if session.setup.theme == .sciFi { return try await generateScifiOpening(session: session) }
        if session.setup.theme == .adventure { return try await generateScifiOpening(session: session, genre: "adventure") }
        if session.setup.theme == .horror { return try await generateScifiOpening(session: session, genre: "horror") }
        try screenSetup(session)
        let library = TemplateLibrary.shared
        let templateSet = min(max(AppConfig.localTemplateSet, 1), 3)
        // Ask the model for places and for roles that fit the reader's setting (checked in
        // code; the built-in lists are the fallback), then make the case around three of each.
        let setting = settingText(of: session)
        let settingParts = settingInput(of: session)
        let era = settingParts.era
        let mood = Self.mood(for: session.setup.tone)
        let heroParts = HeroInput(LocalLLMGuard.cleanedInput(session.setup.heroName, maxLength: LocalLLMGuard.maxHeroNameLength))
        let heroFirst = LocalLLMGuard.firstName(of: session.setup.heroName)
        if AppConfig.logTemplateRun {
            print("\(Self.logTag) INPUT hero: name \"\(heroParts.name)\", occupation \"\(heroParts.occupation)\", detail \"\(heroParts.detail)\"; setting: place \"\(settingParts.place)\", timeframe \"\(settingParts.timeframe)\", detail \"\(settingParts.detail)\"; era year \(era.year.map(String.init) ?? "unknown")\(era.isFuture ? " (future)" : "")")
        }
        TemplateRegressionRecorder.shared.note("INPUT hero \"\(heroParts.name)\" / \"\(heroParts.occupation)\"; setting \"\(settingParts.place)\" / \"\(settingParts.timeframe)\" / \"\(settingParts.detail)\"; era year \(era.year.map(String.init) ?? "unknown")")
        let landmarks = await TemplateLandmarks.suggest(genre: "mystery", genreName: "mystery", setting: settingParts, mood: mood, hero: heroFirst)
        let placeSuggestion = await TemplatePlaceSuggester.suggest(
            kind: .place, genre: "mystery", setting: setting, purpose: "search for something that went missing", mood: mood, hero: heroFirst,
            note: settingParts.promptNote, era: era,
            realNames: landmarks.source == "real" && AppConfig.localLandmarkPlaces
        )
        let roleSuggestion = await TemplatePlaceSuggester.suggest(
            kind: .role, genre: "mystery", avoidRoles: MysterySanity.avoidedRoleWords, roleRule: MysterySanity.roleRule,
            setting: setting, purpose: "", mood: mood, hero: heroFirst, note: settingParts.promptNote, era: era
        )
        // The sounds, sights and smells of the setting (short lists, checked in code; the
        // built-in pools top up what is missing).
        var paletteSuggestion = await TemplateSettingPalette.suggest(setting: setting, mood: mood, genre: "mystery", hero: heroFirst, cast: [], note: settingParts.promptNote, era: era)
        let flavorSuggestion = await TemplateFlavorLists.suggest(setting: setting, mood: mood, genre: "mystery", hero: heroFirst, job: heroParts.occupation, cast: [], note: settingParts.promptNote, era: era, skipping: Set(TemplateFlavorLists.deferredKinds(genre: "mystery")))
        TemplateRegressionRecorder.shared.note("FLAVOR LISTS from the model: " + TemplateFlavorLists.Kind.allCases.filter { $0.appliesTo(genre: "mystery") && !TemplateFlavorLists.deferredKinds(genre: "mystery").contains($0) }.map { "\($0.heading.lowercased()) \(flavorSuggestion.list(for: $0).count)/\($0.needed)" }.joined(separator: ", "))
        paletteSuggestion.landmarkSights = TemplateLandmarks.sights(from: landmarks.usable ? landmarks.names : [], era: era)
        TemplateRegressionRecorder.shared.note("LANDMARKS (\(landmarks.source)): " + (landmarks.usable ? landmarks.names.joined(separator: "; ") : "none (\(landmarks.note))"))
        // The hero's gender (name list, else the model, else unknown = "they").
        let heroGender = await TemplateNameGender.infer(firstName: heroFirst, stated: heroParts.statedGender)
        if AppConfig.logTemplateRun { print("\(Self.logTag) HERO GENDER \(heroGender.note)") }
        TemplateRegressionRecorder.shared.note("HERO GENDER \(heroFirst): \(heroGender.note)")
        TemplateRegressionRecorder.shared.note("From the model: places \(placeSuggestion.places.count), roles \(roleSuggestion.places.count), sounds \(paletteSuggestion.sounds.count), sights \(paletteSuggestion.sights.count), smells \(paletteSuggestion.smells.count) (a case needs 3, 3, 3, 3, 2; the built-in lists top up)")
        // The case is made again (up to three times) when the common-sense check finds a
        // problem with it; the sound one, or else the one with fewest problems, is used.
        var chosenCase: TemplateStoryState?
        var chosenProblems: [String] = []
        for round in 1...3 {
            let candidate = TemplateStoryState.newMystery(
                hero: session.setup.heroName,
                heroGender: heroGender.gender,
                namePool: session.namePool,
                excluding: [session.setup.setting],
                templateSet: templateSet,
                library: library,
                suggestedPlaces: placeSuggestion.places,
                suggestedRoles: roleSuggestion.places,
                suggestedRoleTasks: roleSuggestion.tasks,
                suggestedPalette: paletteSuggestion,
                suggestedFlavor: flavorSuggestion,
                era: era
            )
            let problems = MysterySanity.caseProblems(candidate.mystery)
            if AppConfig.logTemplateRun && !problems.isEmpty {
                print("\(Self.logTag) CASE CHECK (case \(round) of up to 3) found: \(problems.joined(separator: "; "))")
            }
            if chosenCase == nil || problems.count < chosenProblems.count {
                chosenCase = candidate
                chosenProblems = problems
            }
            if problems.isEmpty { break }
        }
        if AppConfig.logTemplateRun {
            let verdict = chosenProblems.isEmpty ? "ok" : "STILL HAS PROBLEMS, used anyway: " + chosenProblems.joined(separator: "; ")
            print("\(Self.logTag) CASE CHECK \(verdict)")
        }
        TemplateRegressionRecorder.shared.note("CASE CHECK " + (chosenProblems.isEmpty ? "ok" : "STILL HAS PROBLEMS, used anyway: " + chosenProblems.joined(separator: "; ")))
        chosenCase?.landmarks = landmarks.usable ? landmarks.names : nil
        chosenCase?.deferredFlavor = TemplateFlavorLists.deferredHeadings(genre: "mystery")
        session.templateState = chosenCase
        let firstPart = try await writePart(1, branch: nil, partsWritten: 0, session: session, recordedIdea: "(begin the story -- opening scene)")
        // Part 1 is written: what this story drew now counts as seen (see `TemplateVariety`).
        TemplateVariety.record(session.templateState?.variety)
        return firstPart
    }

    // MARK: - A new Romance

    /// Starts a Romance (template set 11): places, jobs and sounds that fit the reader's setting come from the
    /// model (checked in code), then code decides the whole story around the love interest the reader named,
    /// if any: the friend, the third person, the mix-up and who each person is.
    private func generateRomanceOpening(session: StoryGenerationSession) async throws -> GeneratedFragment {
        try screenSetup(session)
        if let interest = session.setup.loveInterest,
           LocalLLMGuard.screenInput(LocalLLMGuard.cleanedInput(interest, maxLength: LocalLLMGuard.maxHeroNameLength)) != nil {
            throw LocalLLMGuard.blockedError(LocalLLMGuard.blockedSetupMessage)
        }
        let library = TemplateLibrary.shared
        let setting = settingText(of: session)
        let settingParts = settingInput(of: session)
        let era = settingParts.era
        let mood = Self.mood(for: session.setup.tone)
        let heroParts = HeroInput(LocalLLMGuard.cleanedInput(session.setup.heroName, maxLength: LocalLLMGuard.maxHeroNameLength))
        let heroFirst = LocalLLMGuard.firstName(of: session.setup.heroName)
        let partnerParts = session.setup.loveInterestInput
        let partnerTyped = partnerParts.map { LocalLLMGuard.firstName(of: $0.name) } ?? ""
        if AppConfig.logTemplateRun {
            print("\(Self.logTag) INPUT (romance) hero: name \"\(heroParts.name)\", occupation \"\(heroParts.occupation)\"; love interest: name \"\(partnerParts?.name ?? "")\", occupation \"\(partnerParts?.occupation ?? "")\", detail \"\(partnerParts?.detail ?? "")\"; setting: place \"\(settingParts.place)\", timeframe \"\(settingParts.timeframe)\", detail \"\(settingParts.detail)\"")
        }
        TemplateRegressionRecorder.shared.note("INPUT (romance) hero \"\(heroParts.name)\"; love interest \"\(partnerParts?.name ?? "")\" / \"\(partnerParts?.occupation ?? "")\"; setting \"\(settingParts.place)\" / \"\(settingParts.timeframe)\" / \"\(settingParts.detail)\"")
        let landmarks = await TemplateLandmarks.suggest(genre: "romance", genreName: "romance", setting: settingParts, mood: mood, hero: heroFirst)
        let placeSuggestion = await TemplatePlaceSuggester.suggest(
            kind: .place, genre: "romance", setting: setting, purpose: "meet someone and spend a pleasant hour", mood: mood, hero: heroFirst,
            note: settingParts.promptNote, era: era,
            realNames: landmarks.source == "real" && AppConfig.localLandmarkPlaces
        )
        let roleSuggestion = await TemplatePlaceSuggester.suggest(
            kind: .role, genre: "romance", avoidRoles: MysterySanity.avoidedRoleWords, roleRule: MysterySanity.roleRule,
            setting: setting, purpose: "", mood: mood, hero: heroFirst, note: settingParts.promptNote, era: era
        )
        var paletteSuggestion = await TemplateSettingPalette.suggest(setting: setting, mood: mood, genre: "romance", hero: heroFirst, cast: [], note: settingParts.promptNote, era: era)
        let flavorSuggestion = await TemplateFlavorLists.suggest(setting: setting, mood: mood, genre: "romance", hero: heroFirst, job: heroParts.occupation, cast: [], note: settingParts.promptNote, era: era, skipping: Set(TemplateFlavorLists.deferredKinds(genre: "romance")))
        TemplateRegressionRecorder.shared.note("FLAVOR LISTS from the model: " + TemplateFlavorLists.Kind.allCases.filter { $0.appliesTo(genre: "romance") && !TemplateFlavorLists.deferredKinds(genre: "romance").contains($0) }.map { "\($0.heading.lowercased()) \(flavorSuggestion.list(for: $0).count)/\($0.needed)" }.joined(separator: ", "))
        paletteSuggestion.landmarkSights = TemplateLandmarks.sights(from: landmarks.usable ? landmarks.names : [], era: era)
        TemplateRegressionRecorder.shared.note("LANDMARKS (\(landmarks.source)): " + (landmarks.usable ? landmarks.names.joined(separator: "; ") : "none (\(landmarks.note))"))
        let heroGender = await TemplateNameGender.infer(firstName: heroFirst, stated: heroParts.statedGender)
        if AppConfig.logTemplateRun { print("\(Self.logTag) HERO GENDER \(heroGender.note)") }
        TemplateRegressionRecorder.shared.note("HERO GENDER \(heroFirst): \(heroGender.note)")
        var partnerGender: String?
        if !partnerTyped.isEmpty, let parts = partnerParts {
            let inferred = await TemplateNameGender.infer(firstName: partnerTyped, stated: parts.statedGender)
            partnerGender = inferred.gender
            if AppConfig.logTemplateRun { print("\(Self.logTag) LOVE INTEREST GENDER \(inferred.note)") }
            TemplateRegressionRecorder.shared.note("LOVE INTEREST GENDER \(partnerTyped): \(inferred.note)")
        }
        TemplateRegressionRecorder.shared.note("From the model: places \(placeSuggestion.places.count), roles \(roleSuggestion.places.count), sounds \(paletteSuggestion.sounds.count), sights \(paletteSuggestion.sights.count), smells \(paletteSuggestion.smells.count)")
        var chosen: TemplateStoryState?
        var chosenProblems: [String] = []
        for round in 1...3 {
            let candidate = TemplateStoryState.newRomance(
                hero: session.setup.heroName,
                heroGender: heroGender.gender,
                partnerName: partnerTyped.isEmpty ? nil : partnerTyped,
                partnerOccupation: partnerParts?.occupation ?? "",
                partnerDetail: partnerParts?.detail ?? "",
                partnerGender: partnerGender,
                namePool: session.namePool,
                excluding: [session.setup.setting],
                library: library,
                suggestedPlaces: placeSuggestion.places,
                suggestedRoles: roleSuggestion.places,
                suggestedRoleTasks: roleSuggestion.tasks,
                suggestedPalette: paletteSuggestion,
                suggestedFlavor: flavorSuggestion,
                era: era
            )
            let problems = RomanceSanity.caseProblems(candidate.mystery)
            if AppConfig.logTemplateRun && !problems.isEmpty {
                print("\(Self.logTag) CASE CHECK (story \(round) of up to 3) found: \(problems.joined(separator: "; "))")
            }
            if chosen == nil || problems.count < chosenProblems.count {
                chosen = candidate
                chosenProblems = problems
            }
            if problems.isEmpty { break }
        }
        if AppConfig.logTemplateRun {
            let verdict = chosenProblems.isEmpty ? "ok" : "STILL HAS PROBLEMS, used anyway: " + chosenProblems.joined(separator: "; ")
            print("\(Self.logTag) CASE CHECK \(verdict)")
        }
        TemplateRegressionRecorder.shared.note("CASE CHECK " + (chosenProblems.isEmpty ? "ok" : "STILL HAS PROBLEMS, used anyway: " + chosenProblems.joined(separator: "; ")))
        chosen?.landmarks = landmarks.usable ? landmarks.names : nil
        chosen?.deferredFlavor = TemplateFlavorLists.deferredHeadings(genre: "romance")
        session.templateState = chosen
        let firstPart = try await writePart(1, branch: nil, partsWritten: 0, session: session, recordedIdea: "(begin the story -- opening scene)")
        // Part 1 is written: what this story drew now counts as seen (see `TemplateVariety`).
        TemplateVariety.record(session.templateState?.variety)
        return firstPart
    }

    // MARK: - A new Fantasy

    /// Starts a Fantasy (template set 21): places for the hero's ordinary world and sounds that fit the reader's
    /// setting come from the model (checked in code), then code decides the whole journey: the cast, the road,
    /// one quest and one flaw (see `FantasyJourney`).
    private func generateFantasyOpening(session: StoryGenerationSession) async throws -> GeneratedFragment {
        try screenSetup(session)
        let library = TemplateLibrary.shared
        let setting = settingText(of: session)
        let settingParts = settingInput(of: session)
        let era = settingParts.era
        let mood = Self.mood(for: session.setup.tone)
        let heroParts = HeroInput(LocalLLMGuard.cleanedInput(session.setup.heroName, maxLength: LocalLLMGuard.maxHeroNameLength))
        let heroFirst = LocalLLMGuard.firstName(of: session.setup.heroName)
        if AppConfig.logTemplateRun {
            print("\(Self.logTag) INPUT (fantasy) hero: name \"\(heroParts.name)\", occupation \"\(heroParts.occupation)\", detail \"\(heroParts.detail)\"; setting: place \"\(settingParts.place)\", timeframe \"\(settingParts.timeframe)\", detail \"\(settingParts.detail)\"")
        }
        TemplateRegressionRecorder.shared.note("INPUT (fantasy) hero \"\(heroParts.name)\" / \"\(heroParts.occupation)\"; setting \"\(settingParts.place)\" / \"\(settingParts.timeframe)\" / \"\(settingParts.detail)\"")
        // All three places are built in: the model's home places came back as odd spots ("window sill"), and the journey leaves home anyway.
        let placeSuggestion: (places: [String], note: String) = ([], "built-in lists only")
        let landmarks = await TemplateLandmarks.suggest(genre: "fantasy", genreName: "fantasy", setting: settingParts, mood: mood, hero: heroFirst)
        var paletteSuggestion = await TemplateSettingPalette.suggest(setting: setting, mood: mood, genre: "fantasy", hero: heroFirst, cast: [], note: settingParts.promptNote, era: era)
        // Eight short lists that fit the place, the time and the hero's job (clothes, food, small tasks, plants, animals, market goods, greetings, farewells).
        let flavorSuggestion = await TemplateFlavorLists.suggest(setting: setting, mood: mood, genre: "fantasy", hero: heroFirst, job: heroParts.occupation, cast: [], note: settingParts.promptNote, era: era, skipping: Set(TemplateFlavorLists.deferredKinds(genre: "fantasy")))
        TemplateRegressionRecorder.shared.note("FLAVOR LISTS from the model: " + TemplateFlavorLists.Kind.allCases.filter { $0.appliesTo(genre: "fantasy") && !TemplateFlavorLists.deferredKinds(genre: "fantasy").contains($0) }.map { "\($0.heading.lowercased()) \(flavorSuggestion.list(for: $0).count)/\($0.needed)" }.joined(separator: ", "))
        paletteSuggestion.landmarkSights = TemplateLandmarks.sights(from: landmarks.usable ? landmarks.names : [], era: era)
        TemplateRegressionRecorder.shared.note("LANDMARKS (\(landmarks.source)): " + (landmarks.usable ? landmarks.names.joined(separator: "; ") : "none (\(landmarks.note))"))
        let heroGender = await TemplateNameGender.infer(firstName: heroFirst, stated: heroParts.statedGender)
        if AppConfig.logTemplateRun { print("\(Self.logTag) HERO GENDER \(heroGender.note)") }
        TemplateRegressionRecorder.shared.note("HERO GENDER \(heroFirst): \(heroGender.note)")
        TemplateRegressionRecorder.shared.note("From the model: places \(placeSuggestion.places.count), sounds \(paletteSuggestion.sounds.count), sights \(paletteSuggestion.sights.count), smells \(paletteSuggestion.smells.count)")
        var chosen: TemplateStoryState?
        var chosenProblems: [String] = []
        for round in 1...3 {
            let candidate = TemplateStoryState.newFantasy(
                hero: session.setup.heroName,
                heroGender: heroGender.gender,
                heroOccupation: heroParts.occupation,
                namePool: session.namePool,
                excluding: [session.setup.setting],
                library: library,
                suggestedPlaces: placeSuggestion.places,
                suggestedPalette: paletteSuggestion,
                suggestedFlavor: flavorSuggestion,
                era: era
            )
            let problems = FantasySanity.caseProblems(candidate.mystery)
            if AppConfig.logTemplateRun && !problems.isEmpty {
                print("\(Self.logTag) CASE CHECK (story \(round) of up to 3) found: \(problems.joined(separator: "; "))")
            }
            if chosen == nil || problems.count < chosenProblems.count {
                chosen = candidate
                chosenProblems = problems
            }
            if problems.isEmpty { break }
        }
        if AppConfig.logTemplateRun {
            let verdict = chosenProblems.isEmpty ? "ok" : "STILL HAS PROBLEMS, used anyway: " + chosenProblems.joined(separator: "; ")
            print("\(Self.logTag) CASE CHECK \(verdict)")
        }
        TemplateRegressionRecorder.shared.note("CASE CHECK " + (chosenProblems.isEmpty ? "ok" : "STILL HAS PROBLEMS, used anyway: " + chosenProblems.joined(separator: "; ")))
        chosen?.landmarks = landmarks.usable ? landmarks.names : nil
        chosen?.deferredFlavor = TemplateFlavorLists.deferredHeadings(genre: "fantasy")
        session.templateState = chosen
        let firstPart = try await writePart(1, branch: nil, partsWritten: 0, session: session, recordedIdea: "(begin the story -- opening scene)")
        // Part 1 is written: what this story drew now counts as seen (see `TemplateVariety`).
        TemplateVariety.record(session.templateState?.variety)
        return firstPart
    }

    // MARK: - A new Science Fiction

    /// Starts a Science Fiction (template set 31): sounds and sights that fit the reader's setting come from the model
    /// (checked in code), then code decides the whole mission: the cast, the three places, one mission and one flaw
    /// (see `ScifiMission`). The mission's kind (ship or colony) is matched against the Setting box.
    private func generateScifiOpening(session: StoryGenerationSession, genre: String = "scifi") async throws -> GeneratedFragment {
        try screenSetup(session)
        let cfg = JourneyGenre.of(genre)
        let library = TemplateLibrary.shared
        let setting = settingText(of: session)
        let settingParts = settingInput(of: session)
        let era = settingParts.era
        let mood = Self.mood(for: session.setup.tone)
        let heroParts = HeroInput(LocalLLMGuard.cleanedInput(session.setup.heroName, maxLength: LocalLLMGuard.maxHeroNameLength))
        let heroFirst = LocalLLMGuard.firstName(of: session.setup.heroName)
        if AppConfig.logTemplateRun {
            print("\(Self.logTag) INPUT (\(cfg.name)) hero: name \"\(heroParts.name)\", occupation \"\(heroParts.occupation)\", detail \"\(heroParts.detail)\"; setting: place \"\(settingParts.place)\", timeframe \"\(settingParts.timeframe)\", detail \"\(settingParts.detail)\"")
        }
        TemplateRegressionRecorder.shared.note("INPUT (\(cfg.name)) hero \"\(heroParts.name)\" / \"\(heroParts.occupation)\"; setting \"\(settingParts.place)\" / \"\(settingParts.timeframe)\" / \"\(settingParts.detail)\"")
        // All three places are built in (the model's home places came back as odd spots), and the mission leaves home anyway.
        let placeSuggestion: (places: [String], note: String) = ([], "built-in lists only")
        let landmarks = await TemplateLandmarks.suggest(genre: genre, genreName: cfg.name, setting: settingParts, mood: mood, hero: heroFirst)
        // A spaceship or a space station gets a palette of machines and lights, not of grass and sand (Science Fiction only).
        let vesselKind = genre == "scifi" ? TemplateStoryState.scifiKind(of: settingParts.place) : ""
        var paletteSuggestion = await TemplateSettingPalette.suggest(setting: setting, mood: mood, genre: cfg.name, hero: heroFirst, cast: [], note: settingParts.promptNote + TemplateSettingPalette.vesselNote(kind: vesselKind), era: era)
        paletteSuggestion = TemplateSettingPalette.withoutLandscape(paletteSuggestion, kind: vesselKind)
        let flavorSuggestion = await TemplateFlavorLists.suggest(setting: setting, mood: mood, genre: genre, hero: heroFirst, job: heroParts.occupation, cast: [], note: settingParts.promptNote, era: era, vessel: vesselKind == "ship" || vesselKind == "station", skipping: Set(TemplateFlavorLists.deferredKinds(genre: genre)))
        TemplateRegressionRecorder.shared.note("FLAVOR LISTS from the model: " + TemplateFlavorLists.Kind.allCases.filter { $0.appliesTo(genre: genre) && !TemplateFlavorLists.deferredKinds(genre: genre).contains($0) }.map { "\($0.heading.lowercased()) \(flavorSuggestion.list(for: $0).count)/\($0.needed)" }.joined(separator: ", "))
        paletteSuggestion.landmarkSights = TemplateLandmarks.sights(from: landmarks.usable ? landmarks.names : [], era: era)
        TemplateRegressionRecorder.shared.note("LANDMARKS (\(landmarks.source)): " + (landmarks.usable ? landmarks.names.joined(separator: "; ") : "none (\(landmarks.note))"))
        let heroGender = await TemplateNameGender.infer(firstName: heroFirst, stated: heroParts.statedGender)
        if AppConfig.logTemplateRun { print("\(Self.logTag) HERO GENDER \(heroGender.note)") }
        TemplateRegressionRecorder.shared.note("HERO GENDER \(heroFirst): \(heroGender.note)")
        TemplateRegressionRecorder.shared.note("From the model: places \(placeSuggestion.places.count), sounds \(paletteSuggestion.sounds.count), sights \(paletteSuggestion.sights.count), smells \(paletteSuggestion.smells.count)")
        var chosen: TemplateStoryState?
        var chosenProblems: [String] = []
        for round in 1...3 {
            let candidate = TemplateStoryState.newScifi(
                hero: session.setup.heroName,
                heroGender: heroGender.gender,
                heroOccupation: heroParts.occupation,
                namePool: session.namePool,
                excluding: [session.setup.setting],
                library: library,
                suggestedPalette: paletteSuggestion,
                suggestedFlavor: flavorSuggestion,
                era: era,
                settingText: setting + " " + settingParts.detail,
                genre: genre
            )
            let problems = ScifiSanity.caseProblems(candidate.mystery)
            if AppConfig.logTemplateRun && !problems.isEmpty {
                print("\(Self.logTag) CASE CHECK (story \(round) of up to 3) found: \(problems.joined(separator: "; "))")
            }
            if chosen == nil || problems.count < chosenProblems.count {
                chosen = candidate
                chosenProblems = problems
            }
            if problems.isEmpty { break }
        }
        if AppConfig.logTemplateRun {
            let verdict = chosenProblems.isEmpty ? "ok" : "STILL HAS PROBLEMS, used anyway: " + chosenProblems.joined(separator: "; ")
            print("\(Self.logTag) CASE CHECK \(verdict)")
        }
        TemplateRegressionRecorder.shared.note("CASE CHECK " + (chosenProblems.isEmpty ? "ok" : "STILL HAS PROBLEMS, used anyway: " + chosenProblems.joined(separator: "; ")))
        chosen?.landmarks = landmarks.usable ? landmarks.names : nil
        chosen?.deferredFlavor = TemplateFlavorLists.deferredHeadings(genre: genre)
        session.templateState = chosen
        let firstPart = try await writePart(1, branch: nil, partsWritten: 0, session: session, recordedIdea: "(begin the story -- opening scene)")
        // Part 1 is written: what this story drew now counts as seen (see `TemplateVariety`).
        TemplateVariety.record(session.templateState?.variety)
        return firstPart
    }

    func generateContinuation(session: StoryGenerationSession, idea: String) async throws -> GeneratedFragment {
        guard handles(session.setup), let state = session.templateState else {
            return try await fallback.generateContinuation(session: session, idea: idea)
        }
        let cleaned = try screenedIdea(idea, session: session)
        let number = min(max(session.upcomingFragmentNumber, Self.firstChoicePart), Self.lastChoicePart)
        let branch = chosenBranch(for: cleaned, part: number, state: state, session: session)
        return try await writePart(number, branch: branch, partsWritten: number - 1, session: session, recordedIdea: nil)
    }

    func generateChangedFragment(session: StoryGenerationSession, idea: String) async throws -> GeneratedFragment {
        guard handles(session.setup), let state = session.templateState else {
            return try await fallback.generateChangedFragment(session: session, idea: idea)
        }
        let cleaned = try screenedIdea(idea, session: session)
        let number = min(max(session.fragmentsWrittenSoFar, 1), Self.endingPart)
        var branch: Int?
        if number >= Self.firstChoicePart {
            let library = TemplateLibrary.shared
            let count = state.ideaForms(forPart: number, library: library, setting: settingText(of: session)).count
            if !cleaned.isEmpty, let snapped = state.branchIndex(for: cleaned, part: number, library: library, setting: settingText(of: session)) {
                branch = snapped
            } else {
                // No usable idea: write the part again down a different branch.
                let previous = state.branch(forPart: number)
                branch = (0..<max(count, 1)).filter { $0 != previous }.randomElement() ?? previous ?? 0
            }
        }
        return try await writePart(number, branch: branch, partsWritten: number - 1, session: session, recordedIdea: nil)
    }

    func generateNewChapterOpening(session: StoryGenerationSession, idea: String) async throws -> GeneratedFragment {
        // A Mini Story has five parts and no chapters of its own to template.
        try await fallback.generateNewChapterOpening(session: session, idea: idea)
    }

    func generateEnding(session: StoryGenerationSession, idea: String) async throws -> GeneratedFragment {
        guard handles(session.setup), let state = session.templateState else {
            return try await fallback.generateEnding(session: session, idea: idea)
        }
        let cleaned = try screenedIdea(idea, session: session)
        let branch = chosenBranch(for: cleaned, part: Self.endingPart, state: state, session: session)
        return try await writePart(Self.endingPart, branch: branch, partsWritten: session.fragmentsWrittenSoFar, session: session, recordedIdea: nil)
    }

    // MARK: - Writing one part

    /// Which of the part's three choices a piece of text means; a random one when
    /// it is empty or matches none.
    private func chosenBranch(for idea: String, part: Int, state: TemplateStoryState, session: StoryGenerationSession) -> Int {
        let library = TemplateLibrary.shared
        let count = state.ideaForms(forPart: part, library: library, setting: settingText(of: session)).count
        if !idea.isEmpty, let snapped = state.branchIndex(for: idea, part: part, library: library, setting: settingText(of: session)) {
            return snapped
        }
        return Int.random(in: 0..<max(count, 1))
    }

    private func writePart(_ number: Int, branch: Int?, partsWritten: Int, session: StoryGenerationSession, recordedIdea: String?) async throws -> GeneratedFragment {
        guard var state = session.templateState,
              let part = TemplateLibrary.shared.part(number: number, inSet: state.templateSet) else {
            print("\(Self.logTag) part \(number): no template found.")
            throw NSError(domain: "TemplateStoryTextGenerationService", code: 1, userInfo: [NSLocalizedDescriptionKey: "AI Server Unavailable. Try Again Later."])
        }
        let library = TemplateLibrary.shared
        let setting = settingText(of: session)
        if number == 1 { TemplateRunStats.shared.reset() }
        // The flavor lists that part 1 did not need are asked for now, one call after another, before this part is written.
        if number >= 2, state.deferredFlavor?.isEmpty == false {
            await fillDeferredFlavor(&state, session: session, setting: setting)
            session.templateState = state
        }

        // The reader's choice becomes the part's {idea} sentence.
        var ideaSentence: String?
        var recorded = recordedIdea ?? "(continue)"
        if let branch, number >= Self.firstChoicePart {
            let forms = state.ideaForms(forPart: number, library: library, setting: setting)
            if forms.indices.contains(branch) {
                ideaSentence = forms[branch].past
                recorded = forms[branch].present
                state.recordBranch(branch, forPart: number)
            }
        }

        let mood = Self.mood(for: session.setup.tone)
        var values = state.values(setting: setting, partsWritten: partsWritten, idea: ideaSentence, library: library)
        // The time period and the extra setting description, for the model's prompts and checks.
        let settingParts = settingInput(of: session)
        values["#timeframe"] = settingParts.timeframe
        values["#settingdetail"] = settingParts.detail
        // The hero's and the setting's separate facts, for any template (the Mystery does not use
        // them today): {hero.occupation} {hero.detail} {setting.place} {setting.timeframe}
        // {setting.timeframe.phrase} {setting.detail}.
        let heroParts = HeroInput(LocalLLMGuard.cleanedInput(session.setup.heroName, maxLength: LocalLLMGuard.maxHeroNameLength))
        values["hero.occupation"] = heroParts.occupation
        values["hero.detail"] = heroParts.detail
        values["setting.place"] = settingParts.placePhrase
        values["setting.timeframe"] = settingParts.timeframe
        values["setting.timeframe.phrase"] = settingParts.timeframePhrase
        values["setting.detail"] = settingParts.detail
        // The text around the reader's choice is written for that choice ({choice: a | b | c}).
        values["#branch"] = String(branch ?? 0)
        values["mood"] = mood
        values["stage"] = state.isJourney ? Self.journeyStage(genre: state.genre, forPart: number) : state.isFantasy ? Self.fantasyStage(forPart: number) : (state.isRomance ? Self.romanceStage(forPart: number) : Self.stage(forPart: number))

        var earlier = session.turns.filter { $0.role == .assistant }.map(\.text).joined(separator: "\n\n")
        // The `[WORLD]` paragraphs are for the reader; the slot fillers see the story without them (see TemplateWorldBuilder).
        if !AppConfig.localWorldInLaterPrompts, let world = state.worldText, !world.isEmpty {
            earlier = earlier.replacingOccurrences(of: world, with: "").replacingOccurrences(of: "\n\n\n\n", with: "\n\n")
        }
        if !AppConfig.localCharacterInLaterPrompts, let character = state.characterText, !character.isEmpty {
            earlier = earlier.replacingOccurrences(of: character, with: "").replacingOccurrences(of: "\n\n\n\n", with: "\n\n")
        }
        let startedAt = Date()

        // Write the part, then check the finished part the way a reader would
        // (`TemplateSanity`). If the model's words left an error, write it again once;
        // if that fails too, write it from code only. The best attempt is used.
        let modelOn = AppConfig.localTemplateElaboration != .off
        var attempts: [PartAttempt] = []
        attempts.append(await renderAttempt(label: modelOn ? "model" : "code only", useModel: modelOn, part: part, number: number,
                                            state: state, setting: setting, mood: mood, values: values, earlier: earlier))
        if modelOn, attempts[0].sanity.needsRetry {
            attempts.append(await renderAttempt(label: "model, second try", useModel: true, part: part, number: number,
                                                state: state, setting: setting, mood: mood, values: values, earlier: earlier))
            if attempts[1].sanity.needsRetry {
                attempts.append(await renderAttempt(label: "code only", useModel: false, part: part, number: number,
                                                    state: state, setting: setting, mood: mood, values: values, earlier: earlier))
            }
        }
        var chosenIndex = 0
        for index in attempts.indices where attempts[index].sanity.score < attempts[chosenIndex].sanity.score { chosenIndex = index }
        // Last safety net: the finished part is screened as a whole (the fills were screened one by one,
        // and the reader's typed words at the start). If the best version fails, use the best version that
        // passes; if none does, write the part from code only; if that fails too, stop with a reader-facing error.
        if let category = LocalLLMGuard.screenOutput(attempts[chosenIndex].sanity.text) {
            var safeIndex: Int?
            for index in attempts.indices.sorted(by: { attempts[$0].sanity.score < attempts[$1].sanity.score })
            where !attempts[index].sanity.text.isEmpty && LocalLLMGuard.screenOutput(attempts[index].sanity.text) == nil {
                safeIndex = index
                break
            }
            if safeIndex == nil {
                let codeOnly = await renderAttempt(label: "code only (safety)", useModel: false, part: part, number: number,
                                                   state: state, setting: setting, mood: mood, values: values, earlier: earlier)
                attempts.append(codeOnly)
                if !codeOnly.sanity.text.isEmpty, LocalLLMGuard.screenOutput(codeOnly.sanity.text) == nil { safeIndex = attempts.count - 1 }
            }
            guard let safeIndex = safeIndex else {
                print("\(Self.logTag) part \(number): the finished part failed the content screen (\(category.rawValue)) and no safe version could be written.")
                throw LocalLLMGuard.blockedError(LocalLLMGuard.blockedOutputMessage)
            }
            if AppConfig.logTemplateRun {
                print("\(Self.logTag) part \(number): the chosen version failed the content screen (\(category.rawValue)); using \"\(attempts[safeIndex].label)\" instead.")
            }
            chosenIndex = safeIndex
        }
        let chosen = attempts[chosenIndex]
        var rendered = chosen.rendered
        rendered.marked = chosen.sanity.marked
        rendered.text = chosen.sanity.text
        // World building (part 1 only): the `[WORLD]` tag in the template. It runs here, once, after the part has been
        // written, checked and screened, so no slot, check or re-write ever sees it (see TemplateWorldBuilder). Nothing
        // it writes is rejected; it only gets the same content screen the part passed.
        if number == 1 {
            TemplateMark.logSkippedCall(tag: TemplateWorldBuilder.tag, reasons: [
                (!modelOn, "template elaboration is off"),
                (!AppConfig.localWorldBuilding, "AppConfig.localWorldBuilding is off"),
                (rendered.worldAnchor == nil, "this part's template has no [WORLD] line"),
            ])
        }
        if number == 1, modelOn, AppConfig.localWorldBuilding, let anchor = rendered.worldAnchor {
            let before = rendered.text.components(separatedBy: "\n\n").prefix(anchor).joined(separator: "\n\n")
            let world = await TemplateWorldBuilder.build(
                genre: state.genre, heroName: LocalLLMGuard.firstName(of: session.setup.heroName),
                occupation: heroParts.occupation, setting: settingParts, storySoFar: before,
                landmarks: AppConfig.localLandmarkProse ? (state.landmarks ?? []) : []
            )
            var screened: String?
            if !world.text.isEmpty, let category = LocalLLMGuard.screenOutput(world.text) { screened = category.rawValue }
            state.worldText = nil
            if screened == nil, !world.text.isEmpty {
                state.worldText = world.text
                rendered.text = TemplateWorldBuilder.inserting(world.text, into: rendered.text, afterParagraph: anchor, marked: false)
                rendered.marked = TemplateWorldBuilder.inserting(world.text, into: rendered.marked, afterParagraph: anchor, marked: true, tag: TemplateWorldBuilder.tag)
            }
            if AppConfig.logTemplateRun { print(TemplateWorldBuilder.logBlock(genre: state.genre, outcome: world, screened: screened)) }
            let worldOutcome: String
            if screened != nil {
                worldOutcome = "stopped by the content screen"
            } else if world.text.isEmpty {
                worldOutcome = "nothing added"
            } else {
                worldOutcome = "\(world.text.split(whereSeparator: { $0.isWhitespace }).count) words"
            }
            TemplateRegressionRecorder.shared.note("WORLD BUILDING (\(state.genre)): \(worldOutcome) in " + String(format: "%.1f s", world.seconds))
            TemplateMarkupLog.shared.addResult(tag: TemplateWorldBuilder.tag, seconds: world.seconds, accepted: screened == nil && !world.text.isEmpty,
                                               detail: worldOutcome + (world.notes.isEmpty ? "" : " (" + world.notes.joined(separator: "; ") + ")"))
        }
        // Character development (part 2 only): the `[HERO]` tag in the template. Same pattern as world building and separate
        // from it: it runs here, once, after the part has been written, checked and screened (see TemplateCharacterBuilder).
        if number == 2 {
            TemplateMark.logSkippedCall(tag: TemplateCharacterBuilder.tag, reasons: [
                (!modelOn, "template elaboration is off"),
                (!AppConfig.localCharacterDevelopment, "AppConfig.localCharacterDevelopment is off"),
                (rendered.characterAnchor == nil, "this part's template has no [HERO] line"),
            ])
        }
        if number == 2, modelOn, AppConfig.localCharacterDevelopment, let anchor = rendered.characterAnchor {
            let heroFirst = LocalLLMGuard.firstName(of: session.setup.heroName)
            let known = [values["hero.trait"] ?? "", values["hero.extra"] ?? "", values["hero.habit"] ?? ""].filter { !$0.isEmpty }.joined(separator: " ")
            let character = await TemplateCharacterBuilder.build(
                genre: state.genre, heroName: heroFirst, gender: state.mystery.gender(of: heroFirst),
                occupation: heroParts.occupation, heroDetail: heroParts.detail, setting: settingParts,
                knownFacts: known,
                landmarks: AppConfig.localLandmarkProse ? (state.landmarks ?? []) : []
            )
            var characterScreened: String?
            if !character.text.isEmpty, let category = LocalLLMGuard.screenOutput(character.text) { characterScreened = category.rawValue }
            state.characterText = nil
            if characterScreened == nil, !character.text.isEmpty {
                state.characterText = character.text
                rendered.text = TemplateWorldBuilder.inserting(character.text, into: rendered.text, afterParagraph: anchor, marked: false)
                rendered.marked = TemplateWorldBuilder.inserting(character.text, into: rendered.marked, afterParagraph: anchor, marked: true, tag: TemplateCharacterBuilder.tag)
            }
            if AppConfig.logTemplateRun { print(TemplateCharacterBuilder.logBlock(genre: state.genre, outcome: character, screened: characterScreened)) }
            let characterOutcome: String
            if characterScreened != nil {
                characterOutcome = "stopped by the content screen"
            } else if character.text.isEmpty {
                characterOutcome = "nothing added"
            } else {
                characterOutcome = "\(character.text.split(whereSeparator: { $0.isWhitespace }).count) words"
            }
            TemplateRegressionRecorder.shared.note("CHARACTER DEVELOPMENT (\(state.genre)): \(characterOutcome) in " + String(format: "%.1f s", character.seconds))
            TemplateMarkupLog.shared.addResult(tag: TemplateCharacterBuilder.tag, seconds: character.seconds, accepted: characterScreened == nil && !character.text.isEmpty,
                                               detail: characterOutcome + (character.notes.isEmpty ? "" : " (" + character.notes.joined(separator: "; ") + ")"))
        }
        // Scenery (parts 3 to 5): the `[ROAD]`, `[PLACE]` and `[ROADHOME]` tags. Same pattern again (see TemplateSceneryBuilder): one call,
        // after the part has been written, checked and screened; nothing it writes is rejected.
        for (sceneTag, anchor) in rendered.sceneryAnchors.sorted(by: { $0.value > $1.value }) {
            TemplateMark.logSkippedCall(tag: sceneTag, reasons: [
                (!modelOn, "template elaboration is off"),
                (!AppConfig.localSceneryBuilding, "AppConfig.localSceneryBuilding is off"),
            ])
            guard modelOn, AppConfig.localSceneryBuilding else { continue }
            let before = rendered.text.components(separatedBy: "\n\n").prefix(anchor).joined(separator: "\n\n")
            let scene = await TemplateSceneryBuilder.build(
                tag: sceneTag, genre: state.genre, placeName: (state.genre == "mystery" ? values["place1"] : values["place3"]) ?? "", setting: settingParts, storySoFar: before, kind: state.mystery.scifi?.kind ?? ""
            )
            var sceneScreened: String?
            if !scene.text.isEmpty, let category = LocalLLMGuard.screenOutput(scene.text) { sceneScreened = category.rawValue }
            if sceneScreened == nil, !scene.text.isEmpty {
                rendered.text = TemplateWorldBuilder.inserting(scene.text, into: rendered.text, afterParagraph: anchor, marked: false)
                rendered.marked = TemplateWorldBuilder.inserting(scene.text, into: rendered.marked, afterParagraph: anchor, marked: true, tag: sceneTag)
            }
            if AppConfig.logTemplateRun { print(TemplateSceneryBuilder.logBlock(tag: sceneTag, genre: state.genre, outcome: scene, screened: sceneScreened)) }
            let sceneOutcome = sceneScreened != nil ? "stopped by the content screen" : scene.text.isEmpty ? "nothing added" : "\(scene.text.split(whereSeparator: { $0.isWhitespace }).count) words"
            TemplateRegressionRecorder.shared.note("SCENERY [\(sceneTag)] (\(state.genre)): \(sceneOutcome) in " + String(format: "%.1f s", scene.seconds))
            TemplateMarkupLog.shared.addResult(tag: sceneTag, seconds: scene.seconds, accepted: sceneScreened == nil && !scene.text.isEmpty,
                                               detail: sceneOutcome + (scene.notes.isEmpty ? "" : " (" + scene.notes.joined(separator: "; ") + ")"))
        }
        let seconds = Date().timeIntervalSince(startedAt)
        guard !rendered.text.isEmpty else {
            throw NSError(domain: "TemplateStoryTextGenerationService", code: 2, userInfo: [NSLocalizedDescriptionKey: "AI Server Unavailable. Try Again Later."])
        }

        let recorder = TemplateRegressionRecorder.shared
        if AppConfig.logTemplateRun || recorder.isRecording || AppConfig.miniStoryMarkupMode || AppConfig.miniStoryMarkupTemplate {
            var marked = state.markedParts ?? []
            while marked.count < number { marked.append("") }
            marked[number - 1] = rendered.marked
            state.markedParts = marked
            if TemplateMarkupLog.isOn {
                var logs = state.debugLogs ?? []
                while logs.count < number { logs.append("") }
                let detail = Self.report(number: number, title: part.title, branch: branch, chip: recorded, seconds: seconds,
                                         rendered: rendered, traces: chosen.traces, state: state, earlier: earlier,
                                         setting: setting, mood: mood, modelName: modelName,
                                         attempts: attempts, chosenIndex: chosenIndex, compact: true, partsWritten: partsWritten)
                logs[number - 1] = detail + "\n" + TemplateMarkupLog.shared.drain()
                state.debugLogs = logs
            }
            if AppConfig.logTemplateRun {
                let block = Self.report(number: number, title: part.title, branch: branch, chip: recorded, seconds: seconds,
                                        rendered: rendered, traces: chosen.traces, state: state, earlier: earlier,
                                        setting: setting, mood: mood, modelName: modelName,
                                        attempts: attempts, chosenIndex: chosenIndex, partsWritten: partsWritten)
                print(block)
            }
            if recorder.isRecording {
                recorder.addPart(Self.report(number: number, title: part.title, branch: branch, chip: recorded, seconds: seconds,
                                             rendered: rendered, traces: chosen.traces, state: state, earlier: earlier,
                                             setting: setting, mood: mood, modelName: modelName,
                                             attempts: attempts, chosenIndex: chosenIndex, compact: true, partsWritten: partsWritten))
            }
        }

        session.record(.user, recorded)
        session.record(.assistant, rendered.text)
        session.templateState = state

        // What the reader can pick next: the three choices for the next part.
        let nextChoices = number < Self.endingPart
            ? state.ideaForms(forPart: number + 1, library: library, setting: setting).map(\.present)
            : []
        return GeneratedFragment(
            text: rendered.text,
            suggestions: nextChoices,
            chapterTitle: number == 1 ? state.chapterTitle : nil
        )
    }

    /// One way of writing a part, with what the common-sense check found in it.
    private struct PartAttempt {
        let label: String
        let rendered: TemplateRenderer.Result
        let traces: [SlotTrace]
        let sanity: TemplateSanity.Report
        let seconds: Double
    }

    /// Writes the part once (the model fills the slots, or, with `useModel` false, stock
    /// text does) and checks the result.
    /// Every genre leaves some flavor lists for now (`TemplateFlavorLists.deferredKinds`): asks the model for them, then draws
    /// them again for the rest of the story. Phrases already in the story stay as they are. If the model gives nothing (or flavor lists are
    /// off) the built-in draw made at the opening stays. Done once per story, before part 2 (or the ending, if the story is ended first).
    private func fillDeferredFlavor(_ state: inout TemplateStoryState, session: StoryGenerationSession, setting: String) async {
        guard let pending = state.deferredFlavor, !pending.isEmpty else { return }
        state.deferredFlavor = nil
        let genre = state.genre
        let kinds = TemplateFlavorLists.Kind.allCases.filter { pending.contains($0.heading) && $0.appliesTo(genre: genre) }
        guard !kinds.isEmpty, let current = state.mystery.flavor else { return }
        let startedAt = Date()
        let settingParts = settingInput(of: session)
        let heroParts = HeroInput(LocalLLMGuard.cleanedInput(session.setup.heroName, maxLength: LocalLLMGuard.maxHeroNameLength))
        let heroFirst = LocalLLMGuard.firstName(of: session.setup.heroName)
        let alreadyUsed = TemplateFlavorLists.Kind.allCases.filter { !kinds.contains($0) && $0.appliesTo(genre: genre) }.flatMap { current.list(for: $0) }
        let suggestion = await TemplateFlavorLists.suggest(
            setting: setting, mood: Self.mood(for: session.setup.tone), genre: genre, hero: heroFirst, job: heroParts.occupation,
            cast: state.mystery.castNames, note: settingParts.promptNote, era: settingParts.era, only: kinds, alreadyUsed: alreadyUsed
        )
        let storyText = session.turns.filter { $0.role == .assistant }.map(\.text).joined(separator: "\n\n")
        state.refillDeferredFlavor(from: suggestion, kinds: kinds, storyText: storyText, era: settingParts.era)
        let seconds = Date().timeIntervalSince(startedAt)
        let summary = kinds.map { "\($0.heading.lowercased()) \(suggestion.list(for: $0).count)/\($0.needed)" }.joined(separator: ", ")
        if AppConfig.logTemplateRun { print("\(Self.logTag) FLAVOR LISTS asked before part 2 (\(String(format: "%.1f", seconds)) s): \(summary)") }
        TemplateRegressionRecorder.shared.note("FLAVOR LISTS from the model, asked before part 2: " + summary)
        TemplateMarkupLog.shared.addResult(tag: "FLAVOR LISTS BEFORE PART 2", seconds: seconds, accepted: true, detail: "\(kinds.count) lists asked (\(summary))")
    }

    private func renderAttempt(label: String, useModel: Bool, part: TemplatePart, number: Int, state: TemplateStoryState,
                               setting: String, mood: String, values: [String: String], earlier: String) async -> PartAttempt {
        let filler = TemplateSlotFiller(state: state, setting: setting, mood: mood, partNumber: number, partTitle: part.title, values: values, earlierText: earlier)
        let fill: SlotFiller
        if useModel {
            fill = { request in await filler.complete(request) }
        } else {
            fill = { _ in nil }
        }
        let renderer = TemplateRenderer(library: TemplateLibrary.shared, values: values, fill: fill, modelValueNames: state.modelValueNames, modelPhrases: state.modelPhrases)
        let startedAt = Date()
        let rendered = await renderer.render(part)
        let seconds = Date().timeIntervalSince(startedAt)
        let sanity = TemplateSanity.check(number: number, marked: rendered.marked, misses: rendered.misses, rules: Self.factRules(for: state, setting: setting))
        return PartAttempt(label: label, rendered: rendered, traces: filler.traces, sanity: sanity, seconds: seconds)
    }

    // MARK: - Romance: lines for evaluating a run

    /// Lowercase, straight quotes, single spaces, no end punctuation: for "is this fact in that text" checks.
    private static func romanceNormalized(_ text: String, names: [String] = []) -> String {
        var t = text.lowercased()
        for (curly, plain) in [("\u{2019}", "'"), ("\u{2018}", "'"), ("\u{201C}", "\""), ("\u{201D}", "\"")] {
            t = t.replacingOccurrences(of: curly, with: plain)
        }
        // Names and pronouns count as the same word, so "Matt was there already" and the repaired "He was
        // there already" both match.
        for name in names where !name.isEmpty {
            t = t.replacingOccurrences(of: "\\b" + NSRegularExpression.escapedPattern(for: name.lowercased()) + "\\b", with: "~", options: .regularExpression)
        }
        t = t.replacingOccurrences(of: #"\b(he|she|him|his|her|hers|they|them|their|theirs)\b"#, with: "~", options: .regularExpression)
        t = t.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        return t.trimmingCharacters(in: CharacterSet(charactersIn: " .!?,;:"))
    }

    /// Every code-written fact of the mix-up and the part it belongs in.
    private static func romanceFacts(state: TemplateStoryState, partsWritten: Int? = nil) -> [(label: String, part: Int, text: String)] {
        let m = state.mystery
        guard let r = m.romance else { return [] }
        var facts: [(label: String, part: Int, text: String)] = [
            ("love interest named", 1, m.ally), ("spark", 1, r.spark), ("plan", 1, r.plan),
            ("incident", 2, r.incident), ("false belief", 2, r.belief),
            ("friend named", 3, m.decoy)
        ]
        for index in 0..<min(r.cues.count, r.misreads.count, r.reals.count) {
            facts.append(("cue \(index + 1)", 3, r.cues[index]))
            facts.append(("hero misreads cue \(index + 1)", 3, r.misreads[index]))
            facts.append(("cue \(index + 1) explained", 4, r.reals[index]))
        }
        facts.append(("proof", 4, r.proof ?? ""))
        facts.append(("truth", 4, r.truth))
        if let character = m.character {
            facts.append(("hero habit shown", 3, character.habit))
            facts.append(("habit comes back changed", 5, character.callback))
        }
        if let partsWritten, partsWritten > 0, partsWritten < 4 {
            facts.append(("truth recap (story ended early)", 5, r.truth))
        }
        return facts.filter { !$0.text.isEmpty }
    }

    /// After a Romance part's AUDIT: which of the mix-up's facts that belong in this part are in its text,
    /// how often "they/them/their" appears, and the three choices the reader was offered.
    private static func romanceCheckLines(number: Int, text: String, state: TemplateStoryState, setting: String, partsWritten: Int) -> [String] {
        var lines = ["ROMANCE CHECK (part \(number), \(partsWritten) part(s) written before it)"]
        let names = state.mystery.castNames
        let body = romanceNormalized(text, names: names)
        let here = romanceFacts(state: state, partsWritten: partsWritten).filter { $0.part == number }
        if here.isEmpty {
            lines.append("  facts expected in this part: none")
        } else {
            let marks = here.map { "\($0.label): \(body.contains(romanceNormalized($0.text, names: names)) ? "yes" : "NO")" }
            lines.append("  facts expected in this part: " + marks.joined(separator: "; "))
        }
        let theyCount = (try? NSRegularExpression(pattern: #"\b(they|them|their|theirs|themselves)\b"#, options: [.caseInsensitive]))
            .map { $0.numberOfMatches(in: text, options: [], range: NSRange(text.startIndex..., in: text)) } ?? 0
        let m = state.mystery
        let genders = [("hero", m.hero), ("love interest", m.ally), ("friend", m.decoy), ("third person", m.culprit)]
            .map { "\($0.0) \(m.gender(of: $0.1) ?? "unknown")" }.joined(separator: ", ")
        lines.append("  they/them/their words (speech included): \(theyCount); genders: \(genders)")
        let offered = state.ideaForms(forPart: number, library: TemplateLibrary.shared, setting: setting).map(\.present)
        if !offered.isEmpty {
            lines.append("  choices offered: " + offered.enumerated().map { "\($0.offset + 1)) \($0.element)" }.joined(separator: " | "))
        }
        return lines
    }

    /// At the end of the story: where each fact of the mix-up actually ended up across all the parts.
    private static func romanceChainLines(state: TemplateStoryState) -> [String] {
        let names = state.mystery.castNames
        let parts = (state.markedParts ?? []).map { romanceNormalized(TemplateMark.strip($0), names: names) }
        var lines = ["ROMANCE CAUSAL CHAIN (fact: expected part -> found in)"]
        var missing = 0
        for fact in romanceFacts(state: state, partsWritten: nil) {
            let needle = romanceNormalized(fact.text, names: names)
            let foundIn = parts.indices.filter { !parts[$0].isEmpty && parts[$0].contains(needle) }.map { $0 + 1 }
            let expectedWritten = parts.indices.contains(fact.part - 1) && !parts[fact.part - 1].isEmpty
            let verdict: String
            if foundIn.contains(fact.part) {
                verdict = "ok"
            } else if !foundIn.isEmpty {
                verdict = "found in part \(foundIn.map(String.init).joined(separator: ", ")) only"
            } else if !expectedWritten {
                verdict = "part \(fact.part) was not written (story ended early)"
            } else {
                verdict = "MISSING"
                missing += 1
            }
            lines.append("  \(fact.label): part \(fact.part) -> \(verdict)")
        }
        lines.append(missing == 0 ? "  chain complete" : "  \(missing) fact(s) MISSING from the part they belong in")
        return lines
    }

    // MARK: - Romance: stage, rules and log

    /// The feeling of each part of a Romance, for scene-setting slots.
    static func romanceStage(forPart number: Int) -> String {
        switch number {
        case 1: return "warm and hopeful"
        case 2: return "uneasy and puzzled"
        case 3: return "awkward and tangled, as the day goes wrong"
        case 4: return "very still, as if everything is holding its breath"
        default: return "warm and glad"
        }
    }

    /// The facts the common-sense checks use for this story, by genre.
    static func factRules(for state: TemplateStoryState, setting: String) -> TemplateFactRules {
        if state.isFantasy { return FantasySanity.rules(for: state.mystery, setting: setting) }
        if state.isJourney { return ScifiSanity.rules(for: state.mystery, setting: setting) }
        return state.isRomance ? RomanceSanity.rules(for: state.mystery, setting: setting) : MysterySanity.rules(for: state.mystery, setting: setting)
    }

    /// The part-1 lines of the test-run log for a Romance: who, where, and the whole mix-up.
    private static func romanceCaseLines(state: TemplateStoryState, setting: String) -> [String] {
        let m = state.mystery
        var lines: [String] = []
        lines.append("CASE (romance) hero \(m.hero); love interest \(m.ally), \(m.allyRole); friend \(m.decoy), \(m.decoyRole); third person \(m.culprit), \(m.culpritRole); item \(m.item); setting \(setting)")
        let placeSource = m.placeOptions == nil ? "from the built-in list" : "from the model (all that passed: \((m.placeOptions ?? []).joined(separator: "; ")))"
        lines.append("     places (\(placeSource)): meet \(m.places.first ?? "?") / mix-up \(m.places.dropFirst().first ?? "?") / meet again \(m.places.last ?? "?")")
        let roleSource = m.rolesFromModel == true ? "from the model" : "from the built-in list or the reader"
        lines.append("     roles (\(roleSource)): love interest \(m.allyRole) / friend \(m.decoyRole) / third person \(m.culpritRole)")
        lines.append("     tasks: love interest \(m.allyTasks ?? "(none)") / friend \(m.decoyTasks ?? "(none)") / third person \(m.culpritTasks ?? "(none)")")
        lines.append("     genders: " + (["hero": m.hero, "love interest": m.ally, "friend": m.decoy, "third person": m.culprit].sorted { $0.key < $1.key }
            .map { "\($0.key) \($0.value) = \(m.gender(of: $0.value) ?? "unknown")" }.joined(separator: "; ")))
        if let character = m.character {
            for key in ["hero", "partner", "friend", "other"] { lines.append("     \(key) trait: \(character.traits[key] ?? "(none)")") }
            lines.append("     hero habit: \(character.habit)  [at the end: \(character.callback)]")
            for key in ["hero", "partner", "friend", "other"] { lines.append("     \(key) background: \(character.extras?[key] ?? "(none)")") }
        }
        if let palette = m.palette {
            lines.append("     sounds: \(palette.sounds.joined(separator: " / "))")
            lines.append("     sights: \(palette.sights.joined(separator: " / "))")
            lines.append("     smells: \(palette.smells.joined(separator: " / "))")
        }
        lines += TemplateFlavorLists.logLines(m.flavor, genre: "romance")
        if let r = m.romance {
            lines.append("     love interest typed: occupation \"\(r.partnerOccupation ?? "")\", detail \"\(r.partnerDetail ?? "")\"")
            lines.append("     MIX-UP \"\(r.title)\"")
            lines.append("       want: \(r.want)")
            lines.append("       spark: \(r.spark)")
            lines.append("       plan: \(r.plan)")
            lines.append("       incident (part 2): \(r.incident)")
            lines.append("       false belief: \(r.belief)")
            for index in 0..<min(r.cues.count, r.misreads.count, r.reals.count) {
                lines.append("       cue \(index + 1) (part 3): \(r.cues[index])")
                lines.append("         hero takes it to mean: \(r.misreads[index])")
                lines.append("         really (part 4): \(r.reals[index])")
            }
            lines.append("       proof (part 4): \(r.proof ?? "")")
            lines.append("       truth (part 4): \(r.truth)")
        }
        return lines
    }

    // MARK: - Tone and stage

    /// How the story's tone is put to the model.
    static func mood(for tone: StoryTone) -> String {
        switch tone {
        case .epic: return "grand and adventurous"
        case .humorous: return "light and playful"
        case .dark: return "shadowy and moody"
        case .suspenseful: return "tense and suspenseful"
        case .heartwarming: return "warm and gentle"
        case .wistful: return "quiet and wistful"
        case .cozy: return "cozy and gentle"
        case .dreamlike: return "soft and dreamlike"
        }
    }

    /// The feeling of each part of the story, for scene-setting slots.
    static func stage(forPart number: Int) -> String {
        switch number {
        case 1: return "calm and curious"
        case 2: return "uneasy and curious"
        case 3: return "tense, as trouble gathers"
        case 4: return "very still, as if everything is waiting"
        default: return "calm again"
        }
    }

    // MARK: - The test-run report

    /// Why a slot used stock text: the note, plus what was wrong with each try.
    private static func stockReason(_ trace: SlotTrace?) -> String {
        guard let trace else { return "?" }
        if trace.attempts.isEmpty { return trace.note }
        var tries: [String] = []
        for attempt in trace.attempts { tries.append("try \(attempt.number) \(attempt.verdict)") }
        return trace.note + ": " + tries.joined(separator: " | ")
    }

    /// The block printed after each part: the case (part 1), every slot, the part with
    /// the model's words marked, and the audit. One `print` so the lines stay together.
    private static func report(number: Int, title: String, branch: Int?, chip: String, seconds: Double,
                               rendered: TemplateRenderer.Result, traces: [SlotTrace], state: TemplateStoryState,
                               earlier: String, setting: String, mood: String, modelName: String,
                               attempts: [PartAttempt], chosenIndex: Int, compact: Bool = false, partsWritten: Int = 0) -> String {
        var lines: [String] = []
        let choice = branch.map { "choice \($0 + 1) of 3: \"\(chip)\"" } ?? "no choice"
        lines.append("\(logTag) ===== PART \(number) \(title) | \(choice) | template set \(state.templateSet) | elaboration \(AppConfig.localTemplateElaboration.rawValue) | mood \(mood) | \(String(format: "%.1f", seconds)) s | \(modelName) =====")
        if number == 1 && state.isFantasy {
            lines += fantasyCaseLines(state: state, setting: setting)
        } else if number == 1 && state.isJourney {
            lines += Self.scifiCaseLines(state: state, setting: setting)
        } else if number == 1 && state.isRomance {
            lines += romanceCaseLines(state: state, setting: setting)
        } else if number == 1 {
            let m = state.mystery
            lines.append("CASE hero \(m.hero); ally \(m.ally), \(m.allyRole); decoy \(m.decoy), \(m.decoyRole); culprit \(m.culprit), \(m.culpritRole); item \(m.item); setting \(setting)")
            let placeSource = m.placeOptions == nil ? "from the built-in list" : "from the model (all that passed: \((m.placeOptions ?? []).joined(separator: "; ")))"
            lines.append("     places (\(placeSource)): \(m.places.joined(separator: " / "))")
            let roleSource = m.rolesFromModel == true ? "from the model" : "from the built-in list"
            lines.append("     roles (\(roleSource)): ally \(m.allyRole) / decoy \(m.decoyRole) / culprit \(m.culpritRole)")
            lines.append("     tasks: ally \(m.allyTasks ?? "(none)") / decoy \(m.decoyTasks ?? "(none)") / culprit \(m.culpritTasks ?? "(none)")")
            for (index, clue) in m.clues.enumerated() {
                let proof = (m.proofs?.indices.contains(index) == true) ? "  [recap: \(m.proofs![index])]" : ""
                lines.append("     clue \(index + 1): \(clue)\(proof)")
                if index < 2, let links = m.clueLinks, let tells = m.clueTells, links.indices.contains(index), tells.indices.contains(index) {
                    lines.append("       means: \(links[index]); the culprit \(tells[index])")
                }
            }
            lines.append("     alibi: \(m.alibi)")
            lines.append("     reason: \(m.reason)")
            lines.append("     genders: " + (["hero": m.hero, "ally": m.ally, "decoy": m.decoy, "culprit": m.culprit].sorted { $0.key < $1.key }
                .map { "\($0.key) \($0.value) = \(m.gender(of: $0.value) ?? "unknown (they)")" }.joined(separator: "; ")))
            if let character = m.character {
                for key in ["hero", "ally", "decoy", "culprit"] { lines.append("     \(key) trait: \(character.traits[key] ?? "(none)")") }
                lines.append("     hero habit: \(character.habit)  [at the end: \(character.callback)]")
                for key in ["hero", "ally", "decoy", "culprit"] { lines.append("     \(key) background: \(character.extras?[key] ?? "(none)")") }
            }
            if let palette = m.palette {
                lines.append("     sounds: \(palette.sounds.joined(separator: " / "))")
                lines.append("     sights: \(palette.sights.joined(separator: " / "))")
                lines.append("     smells: \(palette.smells.joined(separator: " / "))")
            }
            lines += TemplateFlavorLists.logLines(m.flavor, genre: "mystery")
            lines.append("     decoy's false motive: \(m.decoyHint ?? "(none)")  [settled: \(m.decoyPeace ?? "(none)")]")
            lines.append("     culprit's motive hint: \(m.reasonHint ?? "(none)")")
            lines.append("     motive detail: \(m.reasonDetail ?? "(none)")")
        }
        if compact {
            // One line for all slots (M2 = written by the model on try 2, S = stock text), then only
            // the slots that had a rejected try or fell back to stock, with the reasons.
            var summary: [String] = []
            for (index, slot) in rendered.slots.enumerated() {
                let trace = traces.indices.contains(index) ? traces[index] : nil
                switch slot.source {
                case .model: summary.append("\(slot.id):M\(trace?.attempts.count ?? 1)")
                case .stock: summary.append("\(slot.id):S")
                }
            }
            lines.append("SLOTS " + summary.joined(separator: " "))
            for (index, slot) in rendered.slots.enumerated() {
                let trace = traces.indices.contains(index) ? traces[index] : nil
                let rejected = (trace?.attempts ?? []).filter { $0.verdict.hasPrefix("rejected") }.map { "try \($0.number) \($0.verdict)" }
                switch slot.source {
                case .stock: lines.append("  [\(slot.id)] STOCK: \(stockReason(trace))")
                case .model: if !rejected.isEmpty { lines.append("  [\(slot.id)] model after: \(rejected.joined(separator: " | "))") }
                }
            }
        } else {
            lines.append("SLOTS (id, tier, priority, who wrote it)")
            for (index, slot) in rendered.slots.enumerated() {
                let trace = traces.indices.contains(index) ? traces[index] : nil
                let tier = trace?.tier ?? "?"
                let priority = trace?.priority ?? "?"
                let head = "  [\(slot.id)] \(tier) \(priority)".padding(toLength: 18, withPad: " ", startingAt: 0)
                switch slot.source {
                case .model:
                    let tries = trace?.attempts.count ?? 1
                    let slotSeconds = String(format: "%.1f", trace?.seconds ?? 0)
                    lines.append("\(head) MODEL  try \(tries) of 3, \(slotSeconds) s: \(slot.words)")
                case .stock:
                    lines.append("\(head) STOCK  (\(stockReason(trace))): \(slot.words)")
                }
            }
        }
        lines.append("TEXT (\u{00AB}model\u{00BB} \u{2039}stock\u{203A})")
        lines.append(TemplateMark.display(rendered.marked))
        let audit = TemplateAudit.auditPart(number: number, clean: rendered.text, marked: rendered.marked, slots: rendered.slots, rules: Self.factRules(for: state, setting: setting), earlier: earlier)
        lines.append("AUDIT")
        for line in audit.lines where !(compact && line.hasPrefix("words new to the story")) { lines.append("  \(line)") }
        lines.append(audit.flags.isEmpty ? "FLAGS none" : "FLAGS")
        for flag in audit.flags { lines.append("  ! \(flag)") }

        if state.isFantasy {
            lines += Self.fantasyCheckLines(number: number, text: rendered.text, state: state, setting: setting, partsWritten: partsWritten)
        }
        if state.isJourney {
            lines += Self.scifiCheckLines(number: number, text: rendered.text, state: state, setting: setting, partsWritten: partsWritten)
        }
        if state.isRomance {
            lines += Self.romanceCheckLines(number: number, text: rendered.text, state: state, setting: setting, partsWritten: partsWritten)
        }

        // The common-sense check of the finished part.
        let sanity = attempts[chosenIndex].sanity
        let allClear = sanity.repairs.isEmpty && sanity.errors.isEmpty && sanity.warnings.isEmpty
        lines.append(allClear && attempts.count == 1 ? "SANITY ok (nothing repaired, no errors, no warnings)" : "SANITY")
        if attempts.count > 1 || !sanity.errors.isEmpty {
            var tries: [String] = []
            for (index, attempt) in attempts.enumerated() {
                let used = index == chosenIndex ? " <- used" : ""
                let secondsText = String(format: "%.1f", attempt.seconds)
                tries.append("\(index + 1) \(attempt.label): \(attempt.sanity.errors.count) error(s), \(attempt.sanity.warnings.count) warning(s), \(secondsText) s\(used)")
            }
            lines.append("  attempts: " + tries.joined(separator: " | ") + "  (run statistics count every attempt)")
        }
        for repair in sanity.repairs { lines.append("  repaired: \(repair)") }
        for error in sanity.errors {
            let kind = error.retryable ? "" : " (template or case, not fixable by writing again)"
            lines.append("  ERROR\(kind): \(error.text)")
        }
        for warning in sanity.warnings { lines.append("  warning: \(warning)") }
        for index in attempts.indices where index != chosenIndex {
            for error in attempts[index].sanity.errors {
                lines.append("  (attempt \(index + 1), \(attempts[index].label), not used) error: \(error.text)")
            }
        }
        if number >= endingPart {
            lines.append("===== STORY SUMMARY =====")
            for line in TemplateAudit.storySummary(markedParts: state.markedParts ?? [], state: state, recurring: Self.factRules(for: state, setting: setting).recurring) { lines.append("  \(line)") }
            for line in TemplateRunStats.shared.summaryLines() { lines.append("  \(line)") }
            if state.isFantasy {
                for line in Self.fantasyChainLines(state: state) { lines.append("  \(line)") }
            }
            if state.isJourney {
                for line in Self.scifiChainLines(state: state) { lines.append("  \(line)") }
            }
            if state.isRomance {
                for line in Self.romanceChainLines(state: state) { lines.append("  \(line)") }
            }
        }
        return lines.joined(separator: "\n")
    }
}

// MARK: - Ending ideas for a Mode 2 story

/// The ending ideas for a story written by templates are the three code-written
/// choices for part 5; any other story goes to `fallback`.
struct TemplateConclusionSuggestionService: ConclusionSuggestionService {
    let fallback: ConclusionSuggestionService

    func generateConclusionSuggestions(context: StoryTitleContext) async throws -> SuggestionsResult {
        guard let state = context.templateState else {
            return try await fallback.generateConclusionSuggestions(context: context)
        }
        let setting = LocalLLMGuard.cleanedInput(context.setting, maxLength: LocalLLMGuard.maxSettingLength)
        let ideas = state.ideaForms(forPart: 5, library: TemplateLibrary.shared, setting: setting).map(\.present)
        guard !ideas.isEmpty else { return try await fallback.generateConclusionSuggestions(context: context) }
        return SuggestionsResult(suggestions: ideas, tokensUsed: 0)
    }
}
