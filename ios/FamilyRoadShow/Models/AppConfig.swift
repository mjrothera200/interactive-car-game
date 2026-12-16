import Foundation

/// App-wide switches meant to be flipped by hand during development — not
/// exposed anywhere in the Settings UI.

enum AppConfig {
    enum DataMode {
        /// Canned, prompt-echoing text and bundled placeholder art — the
        /// no-network, no-API-key mode. Seeds the library with MockData so
        /// there's something to test against immediately.
        case mock
        /// Routes the same calls through whichever `AIProvider` is
        /// selected below instead — real network calls, real API usage.
        /// The library starts empty in this mode only on a genuinely first
        /// launch (see `AppState`/`StoryPersistence`) — once any story
        /// exists it's saved to disk and reloaded on every later launch
        /// regardless of this switch. Switching `dataMode` itself still
        /// only takes effect from a fresh launch, same as before.
        case live
    }

    /// The one switch everything reads: whether AppState's story-generation
    /// calls (continue, change a fragment, start a chapter, open a new
    /// story, generate cover art, suggest titles) run through the mock
    /// generator or a live API. Nothing else in the app needs to change to
    /// flip this — see `AI/AIServiceFactory.swift`.
    ///
    /// Set to `.live` for on-device testing against a real provider —
    /// every generation call now makes a real network request (OpenAI) or
    /// runs a real on-device model (MLX), per `AIProviderPreference`,
    /// below. Flip back to `.mock` for offline/no-cost testing of
    /// everything else in the app.
    static let dataMode: DataMode = .live

    /// Master switch for iCloud Sync (`Sync/CloudSyncManager`). Leave `true` for builds signed with the iCloud
    /// capability (container `iCloud.com.three-coves.familyroadshow`, CloudKit service, push notifications) -- that is
    /// what `FamilyRoadShow.entitlements` and `project.yml` declare. Set it to `false` to run a build that does not have
    /// that capability (for example a quick simulator test without an iCloud account): the app then never touches
    /// CloudKit, and Recently Deleted still works on the iPhone alone.
    static let iCloudSyncEnabled = true

    /// When `true`, a DEBUG build prints what iCloud Sync is doing to the Xcode console, every line starting with
    /// "[iCloudSync]" (type that in the console's filter box to see only sync). Counts, ids and error codes only; no
    /// story text. Has no effect in a Release build.
    static let iCloudSyncLogging = false

    // WHICH live implementation backs `.live` mode — unlike this file's
    // other switches, this one isn't a compile-time constant here: it's a
    // runtime, persisted choice the reader can change from Settings → AI
    // Provider, for exactly this kind of side-by-side testing. See
    // `AIProviderPreference`/`AIProviderKind` (`Models/
    // AIProviderPreference.swift`) and `AIServiceFactory.make()`, which
    // reads it fresh every time it builds the active `AIServices` bundle.

    /// When `true`, the Share/Export sheet shows a debug panel with each
    /// story's running AI token usage (`Story.totalTokensUsed`) and its
    /// estimated dollar cost (`TokenCostEstimator`) — for tracking what a
    /// story actually costs to generate while testing. This is
    /// per-developer visibility, not a feature end users should see:
    /// switched OFF now (set `true` to see the panel again while
    /// tracking costs); delete the panel entirely (see `ShareExportSheet`)
    /// if it is no longer needed.
    static let showAITokenUsageDebugInfo = false

    /// When `true`, every OpenAI HTTP call — chat completions and image
    /// generation alike, success or failure — prints its raw response body
    /// to the Xcode console (tagged `OpenAIDiagnostics.logTag`, so it's
    /// easy to isolate or grep out of a pasted log). A failed call always
    /// logs its raw response, status code, and a plain-English explanation
    /// of that status code regardless of this flag (see
    /// `OpenAIClient.send(_:)`) — this only controls the extra verbosity of
    /// also logging the raw body on ordinary successful calls, which is
    /// useful when tracking down something like a reply that decodes fine
    /// but still isn't quite what was expected. Flip to `true` by hand here
    /// for a debugging session; leave `false` day to day so the console
    /// isn't full of full story text on every request.
    static var logRawAIResponses = false

    /// When `true`, every OpenAI HTTP call logs the exact request body it's
    /// about to send — the same `OpenAIDiagnostics.logTag`-tagged style as
    /// `logRawAIResponses`, but for the outgoing side. A separate flag
    /// rather than folded into `logRawAIResponses` on purpose: the request
    /// body is what's useful when a call fails before any response comes
    /// back at all (a timeout, a dropped connection) — exactly the case
    /// `logRawAIResponses` can't help with, since there's no response body
    /// yet to print — and turning it on doesn't imply you also want every
    /// response body logged, or vice versa. Logged from `OpenAIClient
    /// .send(_:)`, the same single choke point `logRawAIResponses` uses,
    /// so it's covered for every endpoint (chat, Responses API, image
    /// generation/edit) with no per-call-site wiring. Flip to `true` for a
    /// debugging session; leave `false` day to day, same reasoning as
    /// `logRawAIResponses` — a multipart image-edit request body includes
    /// the raw reference photo bytes, not just JSON.
    static var logRawAIRequests = false

    /// When `true`, every OpenAI call logs its token usage as one CSV row —
    /// Story Name,Input Tokens,Cached Tokens,Output Tokens,Reasoning
    /// Tokens,Total Tokens — straight from the "usage" object OpenAI
    /// actually returns (`input_tokens`, `input_tokens_details
    /// .cached_tokens`, `output_tokens`, `output_tokens_details
    /// .reasoning_tokens`, `total_tokens`), rather than just the single
    /// blended `total_tokens` figure `logRawAIResponses`/
    /// `TokenCostEstimator` use. A header row prints once per app launch,
    /// then one data row per call — copy the `USAGE_CSV:`-tagged lines out
    /// of the Xcode console (see `OpenAIDiagnostics.logUsageCSV(storyName:
    /// usage:)`) and paste straight into a spreadsheet for analysis. A
    /// separate flag from `logRawAIResponses`/`logRawAIRequests` on
    /// purpose — this is structured data meant to be collected across a
    /// whole session, not one-off request/response debugging. Flip to
    /// `true` for a data-collection session; leave `false` day to day.
    static var logAIUsageCSV = false

    /// When `true`, every chained Responses-API story-generation call logs
    /// what OpenAI's prompt-cache diagnostics said about it — a `cache_hit`
    /// or `cache_miss` (with `reason`, e.g. `text_format_changed`,
    /// `input_changed`, `model_changed`) comparing this call against the
    /// immediately preceding one in the same story. See
    /// `OpenAIClient.responsesCompletion(...comparisonResponseID:)` for
    /// how the comparison is requested, and `OpenAIDiagnostics
    /// .logCacheDiagnostics(storyName:callSite:diagnostics:)` for the
    /// actual `OpenAIDiagnostics.logTag`-tagged log line. A separate flag
    /// rather than folded into `logRawAIResponses`/`logAIUsageCSV` on
    /// purpose — this controls whether the app even ASKS OpenAI for a
    /// diagnostic comparison in the first place (via
    /// `comparisonResponseID`), not just whether something already in the
    /// response gets printed, so turning it off also means one fewer field
    /// on the outgoing request rather than just quieter logging. OpenAI
    /// docs this as free (no extra cost, doesn't count toward rate
    /// limits), so `true` is fine to leave on for a while, but it's still
    /// its own switch: flip to `false` once caching is confirmed working
    /// and this investigation is done, the same as this file's other
    /// debugging flags.
    static var logPromptCacheDiagnostics = false

    /// When `true`, every on-device MLX model call — both
    /// `MLXStoryTextGenerationService`'s story call and its separate
    /// suggestions call (see that type's own header comment, point 4, for
    /// why those are two calls now) — logs the exact system prompt, the
    /// full conversation history being replayed, and the live instruction
    /// it's about to send. The Local/on-device counterpart to
    /// `logRawAIRequests` above, but logged directly from
    /// `MLXStoryTextGenerationService` rather than from a shared HTTP
    /// client, since there's no HTTP request here to log at one choke
    /// point the way `OpenAIClient.send(_:)` does for every OpenAI call.
    /// A separate flag from `logRawAIRequests` on purpose: that one only
    /// ever applies to the OpenAI-backed providers and has no effect on
    /// the on-device provider at all, and vice versa. Flip to `true` for
    /// a debugging session on the local provider; leave `false` day to
    /// day so the console isn't full of the full system prompt and
    /// conversation history on every local generation call.
    static var logLocalLLMRequests = false

    /// When `true`, every on-device MLX model call logs the raw, unparsed
    /// text the model actually returned — before
    /// `MLXStoryTextGenerationService.parseStoryReply(_:callSite:)`/
    /// `parseSuggestionsReply(_:callSite:)` have done anything to it. The
    /// Local/on-device counterpart to `logRawAIResponses` above, and kept
    /// as its own flag rather than folded into `logLocalLLMRequests` for
    /// the same reason `logRawAIResponses`/`logRawAIRequests` are kept
    /// separate: the request is what's useful when a call never returns
    /// at all, the response is what's useful when a reply comes back but
    /// doesn't parse the way it should — turning one on doesn't imply
    /// wanting the other. Flip to `true` for a debugging session; leave
    /// `false` day to day.
    static var logLocalLLMResponses = false

    /// The compact on-device-model log meant for evaluating a test run,
    /// used INSTEAD of the full request dump (`logLocalLLMRequests`, now
    /// off): per call, the system prompt in full once per app launch (just
    /// its premise line afterwards), how much history was sent plus the
    /// recap of older pieces, the live instruction, how long the model took,
    /// and a result line (word count, paragraphs, chapter title, and the
    /// final suggestion list as the reader sees it). Pairs with
    /// `logLocalLLMResponses` (the raw reply, to compare against what was
    /// kept) and the always-on one-line notes about repeats dropped,
    /// retries, trims and guard blocks.
    static var logLocalLLMCallSummary = false

    /// The two ways the on-device model can write a Mini Story.
    /// `.prompt` (Mode 1): the model writes each part from prompts, with the
    /// prefill pipeline. `.template` (Mode 2, "Advanced Templating"): five
    /// templates written by code own the plot and the model only finishes single
    /// sentences (`design/local-llm-template-fill-v1.md`). Only genres that have
    /// templates (Mystery so far) use Mode 2; every other genre is written in
    /// Mode 1 whichever is chosen. Read on every call, so changing it takes effect
    /// for the next piece.
    enum LocalLLMMode: String {
        case prompt, template
    }
    static var localLLMMode: LocalLLMMode = .template

    /// Audio Mode: play the genre's intro music (see `IntroMusic`) before the story is first narrated. It plays for at
    /// most `audioIntroMaxSeconds` and fades out over the last `audioIntroFadeSeconds` of that; a shorter sound file plays
    /// through and fades over its own last seconds. A genre with no sound file simply has no intro.
    static var audioIntroMusic = true

    /// Plays a short system sound just before the microphone opens in Audio Mode, so the reader knows it is time to speak.
    static var audioListeningCue = true

    /// Audio Mode: when a FINISHED story's narration has to be rendered before it can start (a chapter that was never
    /// narrated, a replay), the genre's music plays during the wait instead of the spoken "Stand by. Warming up
    /// narration." and time-left announcements (the "Warming up narration" screen and countdown still show). It fades out
    /// as the narration starts.
    static var audioWaitMusic = true
    static var audioWaitMusicVolume: Double = 0.8

    /// Audio Mode: at the end of the story the genre's music comes back softly in the background, "The End." is spoken,
    /// then the music rises, holds, and fades out.
    static var audioEndMusic = true
    static var audioEndMusicSoftVolume: Double = 0.2
    static var audioEndMusicLoudVolume: Double = 0.9
    /// Seconds of soft music before "The End." is spoken.
    static var audioEndMusicLeadSeconds: Double = 2.0
    /// After "The End." finishes: seconds to rise to the loud volume, hold there, then fade out.
    static var audioEndMusicRiseSeconds: Double = 2.0
    static var audioEndMusicHoldSeconds: Double = 7.0
    static var audioEndMusicFadeSeconds: Double = 5.0
    static var audioIntroMaxSeconds: Double = 15
    static var audioIntroFadeSeconds: Double = 5
    /// When the narration is still being prepared at the point the music would start to fade, the music keeps playing
    /// (the file loops) and only fades once the narration is ready. Safety limit: after this many seconds in total the
    /// music fades out anyway.
    static var audioIntroMaxWaitSeconds: Double = 180

    /// Audio Mode, new Mini Story, reader without a Short Story plan: when `true`, the Short Story pitch
    /// (`ShortStoryPitch.spokenLines`) is also SPOKEN after "Stand by" while the story is made. OFF for now (Nov 2026): it
    /// competed with the "warming up narration" step. The visual carousel on the Stand By screen is not affected.
    static var audioShortStoryPitchSpoken = false

    /// Mode 2: remember, on this device, which story shapes were already used (the mission / quest / mix-up, the
    /// hero's flaw, the near miss, the missing thing and the culprit's reason ...) and prefer ones not seen yet, so a
    /// reader meets every shape before any repeats (`TemplateVariety`). Turn it off for repeatable test runs.
    static var localTemplateVariety = true

    /// Mode 2: which of the three sets of five templates a NEW story uses (1 to 3).
    /// Only set 1 is written; sets 2 and 3 use set 1 until they are.
    static var localTemplateSet = 1

    /// Mode 2: how much the model writes. `.off`: no model calls at all, the story
    /// is written entirely by code (every slot uses its stock text). `.light`: only
    /// the slots marked "must". `.full`: every slot.
    enum LocalTemplateElaboration: String {
        case off, light, full
    }
    static var localTemplateElaboration: LocalTemplateElaboration = .full

    /// Mode 2: when the hero's first name is not in the built-in list of common names
    /// (`TemplateNameGender`), ask the model once or twice whether it is a man's or a
    /// woman's name. The answer is used only when both answers agree; otherwise the hero is
    /// written with "they". Ignored when `localTemplateElaboration` is `.off`.
    static var localTemplateHeroGenderFromModel = true

    /// Mode 2: before the story starts, ask the model for a few sounds, sights and smells of the
    /// reader's setting (checked in code; short noun phrases only). The templates place them in
    /// code-written sentences, so the atmosphere is specific to the setting and does not depend
    /// on a free-writing slot. Ignored (the built-in lists are used) when
    /// `localTemplateElaboration` is `.off` or the model's lists do not pass the checks.
    static var localTemplateSettingPalette = true

    /// Mode 2 (Fantasy so far): before the story starts, ask the model for eight short lists (clothes, food, small tasks, plants,
    /// animals, market goods, greetings, farewells) that fit the reader's place, time and hero, which the template weaves into
    /// code-written sentences (see `TemplateFlavorLists`). Off: the built-in lists are used.
    static var localTemplateFlavorLists = true
    /// The genres whose later flavor lists are asked from the model just before part 2 instead of at the opening (see
    /// `TemplateFlavorLists.deferredKinds`): the opening is shorter, part 2 takes the same calls. Every call stays synchronous.
    /// Remove a genre from the set to ask for all of its lists at the opening again.
    static var localDeferredFlavorGenres: Set<String> = ["mystery", "romance", "horror", "fantasy", "scifi", "adventure"]
    /// The flavor-list shape checks (word count, weather, plot words, verbs, era words, names, a sentence instead of a phrase ...).
    /// On (the normal setting): they reject. Off: those phrases are kept and the log says what the checks would have rejected.
    /// Empty phrases, the content screen, the all-ages check and repeats are always rejected.
    static var localTemplateFlavorStrictChecks = true

    /// Mode 2 test-run log (one block per part): the case, every slot (who wrote
    /// it, how many tries, why a try was rejected), the part with the model's
    /// words marked, and an audit of how well the part hangs together. Prints at
    /// the end of each part and a story summary after part 5.
    static var logTemplateRun = false

    /// Mini Story Markup Mode (debugging the Mini Story templates): when `true`, the reading pane shows every stretch of
    /// a Mini Story part that the on-device model wrote with a yellow highlight, with the tag of the slot that asked for
    /// it just before it, in brackets (for example `[H2]`, `[WORLD]`, `[HERO]`), so you can see which words came from
    /// the template and which from the model, and which slot to tune. It works for parts written while the switch is
    /// on (the marked text is saved with the story only then); a story written earlier, or a part whose text was edited
    /// by hand, shows a note instead of highlights. Narration, sharing and exports always use the clean text. While it
    /// is on, the console and the export's debug log record every model call (each slot, list, `[WORLD]`, `[HERO]`) with the
    /// time of each try and the values it gave that were accepted or rejected, and why. The prompts are not logged.
    /// Leave `false` for normal use.
    static var miniStoryMarkupMode = false

    /// Mini Story Markup Mode, template side (debugging the Mini Story templates): when `true`, the reading pane shows
    /// every stretch of a Mini Story part that CODE filled in with a blue highlight and the name of what filled it in
    /// just before it, in brackets: a value in the template (`[hero]`, `[place1]`, `[clue1]` ...), a `{pick: ...}` or
    /// `{choice: ...}` (`[pick]`, `[choice]`), or the stock sentence used when the model's words failed the checks or
    /// elaboration is off (`[H2]` in blue instead of yellow). Independent of `miniStoryMarkupMode`: turn on either,
    /// or both to see which words came from the model (yellow) and which from code (blue). Same rules as that switch:
    /// only parts written while it is on carry the markup, and narration and exports use the clean text. It does not
    /// change what is written, but while it is on the common-sense repairs cannot see through the extra markers
    /// around code values, so a rare "a / an" slip next to a value may not be repaired. Leave `false` for normal use.
    static var miniStoryMarkupTemplate = false

    /// Silly Story Markup Mode (checking templates): when `true`, a Silly Story shows where every filled-in value came
    /// from, color-coded with its slot name (cast, player word, trip flavor and where that came from, template choice,
    /// trip setup), and offers "Export Markup" with the marked-up story plus a log of every input: trip, players and
    /// their parts, each word and who gave it, each choice picked, every flavor list with its source, and (from step 9)
    /// every on-device model call with its answers and what the checks kept. Narration and sharing always use the
    /// clean text. ON while templates are being written; turn off before release.
    static var sillyStoryMarkupMode = true

    /// Mode 2: also print, for each slot, the instruction sent to the model and
    /// the end of the text it continues, plus the system prompt once per part.
    /// Verbose; this is what is needed to tune a prompt.
    static var logTemplatePrompts = false

    /// One short line per OpenAI request (endpoint, HTTP status, time,
    /// response size) in place of the raw request/response bodies, which
    /// hold the full story text and, for cover art, the whole base64 image.
    /// Token counts and cost come from `logAIUsageCSV`, not from this.
    /// Follows `logRawAIRequests`: these lines (and the moderation result
    /// line) print only while OpenAI request logging is on, so the console
    /// shows just the AI usage lines otherwise.
    static var logOpenAICallSummary: Bool { logRawAIRequests }

    /// When `true`, a Mini Story's cover-art "brief" (teaser synopsis and picture scene) is written by the on-device
    /// model (`MLXCoverBriefService`); when `false` (the default), OpenAI writes it for every story, reading the story
    /// from the prompt cache where it can. Left off because the small model invented details and picked the wrong
    /// character in testing.
    static var coverBriefOnDevice = false

    /// When `true`, `MemoryMetricsLogger` prints one CSV line of memory
    /// metrics to the console after app launch and after every local
    /// (on-device MLX) model call — see that type's own doc comment for
    /// exactly what's on each line and why. Added for the same
    /// jetsam-crash investigation that led to `MLXModelProvider.respond
    /// (...)`'s `defer { MLX.Memory.clearCache() }`: this is how to
    /// confirm that fix holds, and catch any regression, from a plain
    /// console log instead of needing Instruments attached every run. A
    /// separate flag from `logLocalLLMRequests`/`logLocalLLMResponses`
    /// on purpose — this is quantitative (numbers to paste into a
    /// spreadsheet), those are qualitative (the actual prompt/reply
    /// text), and wanting one doesn't imply wanting the other. Flip to
    /// `false` once the memory picture looks stable; on for now since
    /// that's actively being tracked.
    static var logMemoryMetrics = false

    /// When `true`, the Core ML Kokoro narration path
    /// (`KokoroCoreMLNarrationEngine`) prints its detailed diagnostics to
    /// the console: per-fragment phonemizing summaries, chunk splits, every
    /// chunk's token count / time bucket / wall time, pipeline load time,
    /// pre-warm and pre-render progress, and the countdown estimator's
    /// predicted-vs-actual lines. Off by default -- it's a lot of output
    /// and only needed when tuning speed or checking timings. Independent
    /// of `logMemoryMetrics` above: that one still logs the basic events
    /// (launch, generation start/done with durations, narration requests
    /// with file sizes) and memory figures with this switch off. Warnings
    /// and errors from the engine always print regardless of either.
    static var logKokoroCoreMLDebug = false

    /// When true, the console gets timestamped `[FamilyRoadShow/AudioTiming]` lines for finding out why Audio Mode feels slow:
    /// every OpenAI call with the seconds it took, every narration request (how many fragments and words, how long until
    /// playback starts), each rendered fragment (audio seconds, render seconds, seconds per audio second, seconds spent
    /// waiting for the render lock behind a background render), each chunk with its stage times (duration model with the size
    /// it ran and whether on the CPU or GPU, f0, decoder, generator), pipeline load, pre-warm and pre-render, and the Audio
    /// Mode turn markers (next part asked for, generated, narration requested and finished, listening). Much shorter than
    /// `logKokoroCoreMLDebug`, and independent of it. Printed in DEBUG builds only. Turn it off when the timing question is
    /// answered.
    static var logAudioTimings = false

    /// With `logAudioTimings` on: once per launch, in the background after the first narration is ready, print where Core ML
    /// placed each narration model's operations (GPU, Neural Engine or CPU), read from the compiled models in the cache
    /// (`ComputePlanReport`). For the narration speed investigation (other/narration-speed-investigation-v1.md). Turn it off
    /// if it ever disturbs a timing run.
    static var logComputePlan = false

    /// Cover-art trace (Nov 21, 2026, for the "cover art counted but missing" and "no automatic cover over 5G" reports).
    /// ON: every step of making a cover is logged by `CoverArtLog`, from the moment it is asked for to the moment the
    /// picture is on the screen: whether the automatic Myself cover started (and which condition stopped it), the selfie
    /// size, the network at that moment (Wi-Fi or cellular, the radio type such as 5G, expensive or constrained, every
    /// change while a request is out), the app state (foreground, background, phone locked), the size of each request
    /// and reply, the time each took, any error with its code, the decode check, when the picture was counted, charged
    /// and saved, and each place that then redraws it (the story, Now Playing in the car and on the lock screen, the
    /// CarPlay lists, iCloud Sync). Rows go to the support audit log (category `coverlog`, no story text, titles or
    /// photos) and, in a DEBUG build, to the Xcode console as `[FamilyRoadShow/CoverArt]`. One switch for all of it. OFF by
    /// default (no Xcode console output, and none of the detail rows). Even when it is OFF, a small fixed set of rows
    /// marked `essential` in `CoverArtLog` still goes to the audit log, about six per cover that works and a few more for
    /// one that does not (the hero decision, the automatic-cover check, the request and its result or error code, the
    /// network at that moment, the save). Turn the switch ON to follow a problem step by step.
    static var logCoverArt = false

    /// Narration speed experiment (other/narration-speed-investigation-v1.md, Nov 16, 2026). When true and the five
    /// `kokoro_decoder_har_post_{3,7,10,15,30}s` packages are in `Resources/NarrationModel/KokoroCoreML`, the narration
    /// generator uses those fixed-length packages (one per time bucket) and leaves the flexible
    /// `kokoro_decoder_har_post_range` package unused. When false, narration uses the flexible generator exactly as in 1.2
    /// (the fixed-length packages are then just unused files in the app). To go back: set this to false, or delete the five
    /// fixed-length packages from that folder and rebuild. The switch takes effect only on iOS
    /// `fixedGeneratorsMinimumOSMajor` and later (see `usesFixedLengthGenerators`).
    static var preferFixedLengthGenerators = true

    /// The first iOS major version where the fixed-length generators (on the CPU) replace the flexible generator on the GPU.
    /// The slow GPU path was measured only on iOS 27.2.1 (iPhone 16 Pro); earlier iOS keeps the 1.2 behavior (flexible
    /// generator on the GPU) because nothing shows it is slow there and the CPU could be slower on older chips. Lower this
    /// (the diagnostics tests set it to 0) once a phone on an earlier iOS has been timed and shows the same GPU slowdown.
    static var fixedGeneratorsMinimumOSMajor = 27

    /// True when the fixed-length generators are in use: the switch is on AND this iOS is `fixedGeneratorsMinimumOSMajor` or
    /// later. Everything that chooses a generator or its compute units reads this, never the raw switch.
    static var usesFixedLengthGenerators: Bool {
        preferFixedLengthGenerators && ProcessInfo.processInfo.operatingSystemVersion.majorVersion >= fixedGeneratorsMinimumOSMajor
    }

    /// Only used when the fixed-length generators are in use (`usesFixedLengthGenerators`). True: they run on the CPU
    /// only (Core ML `.cpuOnly`); false: CPU and GPU, as the app did before. Added after the GPU diagnostics
    /// (other/narration-speed-investigation-v1.md): on the iPhone 16 Pro, iOS 27.2.1, the 3 s fixed generator took 0.03 s
    /// per second of audio on the CPU against 0.52 on the GPU. To go back to the GPU only, set this to false.
    static var fixedGeneratorsOnCPU = true

    /// When true, the on-device AI voice prints one console line per word it had to guess the sound of, once per app
    /// launch: `[FamilyRoadShow/Kokoro] <word>: SPELLING GUESS ...` (not in the dictionary: read from spelling), or how the
    /// sound was built (`derived from ...`, `compound: ...`, `possessive of ...`). Use it to find mispronounced words and
    /// add them to `KokoroPronunciationOverrides`. Separate from `logKokoroCoreMLDebug`: no chunk or timing output.
    static var logKokoroUnknownWords = false

    /// When true, Settings > Advanced shows a "Pronunciation Scan" card. Its own on/off switch reveals a "Scan Library"
    /// button that reads every story in the library through the narration voice's word lookup and lists each word that
    /// was NOT taken straight from the dictionary (a spelling guess, or built from known pieces: un- + word, possessive,
    /// compound, word + ending), with the story, the part and the sentence, as a CSV to share. Nothing is changed and
    /// nothing is spoken. Meant for test builds, to find mispronounced words and put them in
    /// `KokoroPronunciationOverrides`. OFF by default: it must be false in a shipping (App Store) build.
    static var showPronunciationScan = false

    /// When true, a Mystery story (Short or Long) is set up with one of the five Mystery flows (Whodunit, Closed Circle,
    /// Cold Case, Falsely Accused, Inverted Mystery) instead of the general flows, and uses their own opening situation
    /// and reveal kind. When false the app behaves as it did before the Mystery
    /// flows existed. See `other/mystery-flows-design-v1.md`.
    static var mysteryFlowsEnabled = true

    /// When true, a Short or Long Story in any other genre (Fantasy, Science Fiction, Thriller, Horror, Romance, Crime,
    /// Historical Fiction, Adventure, Literary Fiction, Drama, Comedy, Western, War & Military, Young Adult, Children's) is
    /// set up with one of that genre's own flows instead of the general ones, and is written with the same clarity-first
    /// prompts as the Mystery flows. When false those stories behave as they did before. See `other/genre-flows-design-v1.md`.
    static var genreFlowsEnabled = true

    /// When true, a genre-flow story is also given a central trouble drawn when it is created (GenreSeeds.swift,
    /// GenreSeedPlanner.swift), so stories in one genre do not keep repeating the same kind of problem. When false it is
    /// written with its flow only, as before. See `other/genre-seeds-pack-v1.md`.
    static var genreSeedsEnabled = true

    /// TEST BUILDS ONLY: when set, every new genre-flow story whose flow fits it uses this seed id (for example
    /// "fantasy-seed-2") instead of a random one. nil (the default) means random. Must be nil in a shipping build.
    static var genreSeedTestForcedID: String? = nil

    /// TEST BUILDS ONLY: when set, every new Mystery-flow story uses this opening situation id (for example
    /// "whodunit-seed-3") instead of a random one. nil (the default) means random. Must be nil in a shipping build.
    static var mysteryTestForcedSeedID: String? = nil

    /// TEST BUILDS ONLY: same for the reveal kind id (for example "whodunit-reveal-2"). Must be nil in a shipping build.
    static var mysteryTestForcedRevealID: String? = nil

    /// TEST BUILDS ONLY: when true, each Short or Long Story call that is written with a flow prints the per-call suggestions
    /// item and the instruction it sends, so the prompts can be read in the Xcode console. MUST BE SET BACK TO false BEFORE A SHIPPING BUILD.
    static var logPlotPrompts = false

    /// When true, Audio Mode writes a diagnostics file on the phone to find out why the microphone or speech recognition
    /// fails (found with Bluetooth AirPods): device and iOS version, permissions, the audio session setup, every audio
    /// route change, each attempt to listen (route, microphone format, whether the engine started, how much sound the
    /// microphone delivered, what the recognizer heard or the error it gave). While it is on, Settings > Advanced shows
    /// "Audio Diagnostics" with Share and Clear buttons, so the file can be sent without Xcode. The file is capped at about
    /// 300 KB. OFF (the AirPods, car Bluetooth and CarPlay microphone problem was solved Oct 23): while it is false nothing
    /// is written, nothing extra is printed and the Settings > Advanced card is hidden. Turn it on again to investigate a
    /// new microphone or headset problem. Must be false in a shipping build.
    static var logAudioDiagnostics = false

    /// Whether Audio Mode keeps its own state right when iOS interrupts the audio (a call, Siri, a navigation prompt in the
    /// car) and starts the narration again afterwards (`VoiceController.handleInterruption`). It pauses itself, so the play
    /// button works (and switches the audio session on first), and starts again when iOS ends the interruption and says to
    /// resume, or when it ends within 30 seconds. It never starts without an "ended" from iOS. Set to false to ignore
    /// interruption events entirely (then iOS stops the audio, the app still shows it playing and the play button does
    /// nothing: not recommended).
    static var handleAudioInterruptions = true

    // MARK: Recap feature

    /// Master switch for the Recap feature (1.2): the "story so far" recap OpenAI writes with each part of a Short or Long
    /// Story, saved as a per-part "recap" Extra. When `true` the recap shows as the "Story so far" card on the Outline
    /// and as the "Story so far" link on the turn screen, the Welcome Back offer is made in the Reading Screen and in
    /// Audio Mode, and the Audio Mode "recap" command works and is listed in Help. Each of these appears only when a
    /// recap exists for the newest part. When `false` none of them is shown (the recap is still requested and saved with
    /// each part). The on-device (Gemma) recap code is no longer reached from anywhere; it stays in the project, unused.
    static var recapEnabled = true

    /// Also (OpenAI recaps, `AppState.saveRecap`): for every new part, one block with the part's text, the recap and
    /// part line OpenAI returned with it, their word counts, and whether the recap was kept or dropped.
    ///
    /// Logs everything the Recap service does to the console (DEBUG builds only): the story text it was given, each
    /// of the three prompts, each raw model reply, every check that passed or failed, which pieces fell back to the
    /// Quick recap, the final recap and how long it took. Copy the console output from Xcode to share a run.
    static var logRecap = false

    // MARK: Voice Lab (hidden test feature)

    /// TEST ONLY. Shows a "Voice Lab" row in Settings: a screen for listening to the shipped voices, the British voices
    /// and blends of two voices (for example an American voice mixed with a British, Spanish or Mandarin one) with the
    /// app's own Kokoro engine. Nothing in the stories or the narration uses it. OFF (the default): the Settings row is not shown. Turn on only to listen.
    /// See the "Voices by genre" section of the "Family Road Show Podcast Feature Design" doc.
    static var voiceLabEnabled = false

    // MARK: Podcast feature (hidden test feature)

    /// Master switch for the Podcast feature: a made-up, funny podcast interview between a host and the hero of a
    /// finished Short or Long Story, written by OpenAI. When `false` the Podcast button is not shown anywhere and
    /// nothing about podcasts is visible. Was ON for the first tests (Nov 5), which gathered the AI usage (see
    /// `logAIUsageCSV`) so the way it will be offered can be decided. See the "Family Road Show Podcast Feature Design" doc.
    static var podcastEnabled = false

    /// Logs everything the Podcast service does to the console (DEBUG builds only): the request, the raw reply, the
    /// word count, the timing, the tokens (input, cached, cache write, output, reasoning) and the estimated cost.
    static var logPodcast = false

    /// True: the episode is requested on the story's own OpenAI response chain (the story is not sent again). Tested on
    /// Nov 5 and set aside: the chain carried about 35,000 tokens that were mostly not served from cache, and the story
    /// instructions on the chain made the model write prose twice instead of the script. False (the default): one
    /// separate request carrying only the story text, with instructions written for the podcast alone.
    static var podcastUsesStoryChain = false

    /// Master switch for everything the app writes to the Xcode console with `print(...)`. OFF: a clean run, no console
    /// output at all (the global `print` below ignores the call). Console output also comes back when ANY of the specific
    /// logging switches above is on (see `anyConsoleLoggingOn`), and always under XCTest, so the tests keep printing their
    /// results. In a Release build (TestFlight, App Store) nothing is ever printed, whatever these switches say.
    static var consolePrintsEnabled = false

    /// True when `consolePrintsEnabled` or any specific logging switch is on.
    static var anyConsoleLoggingOn: Bool {
        consolePrintsEnabled || logRawAIResponses || logRawAIRequests || logAIUsageCSV || logPromptCacheDiagnostics
            || logLocalLLMRequests || logLocalLLMResponses || logLocalLLMCallSummary || logTemplateRun
            || logTemplatePrompts || logMemoryMetrics || logKokoroCoreMLDebug || logKokoroUnknownWords
            || logAudioDiagnostics || logRecap || logPodcast || logAudioTimings || logCoverArt
    }

    /// Forces `DeviceCapability.meetsFreeTierHardwareRequirement` to
    /// `false` regardless of what this device's real RAM reading says —
    /// a way to exercise the "this device doesn't qualify for the free
    /// tier" UI (the one-time startup notice, the locked Microfiction
    /// row on `NewStoryTypePickerView`, `HardwareRequirementSheet`) on
    /// hardware that actually passes, like a real iPhone 16 Pro, without
    /// needing an underpowered device on hand to test with. Doesn't
    /// touch `DeviceCapability.physicalMemoryBytes` or the console log
    /// of it — that keeps reporting the device's real number either way,
    /// only the pass/fail verdict is overridden. Leave `false` day to
    /// day; flip to `true` for one test session, then back.
    static var forceInsufficientHardwareForTesting = false

    /// Fragment cap for every story generated with the on-device/local
    /// LLM provider (`AIProviderKind.local`), regardless of the reader's
    /// subscription plan — there's no way to charge for on-device
    /// compute the app doesn't meter, so this is a flat cap rather than
    /// a plan-driven one. Also doubles as the Microfiction Story fragment
    /// cap (`StoryType.microfiction.fragmentCap` reads this same
    /// constant), since that free-tier story type is defined as "local
    /// LLM, 5 fragments" — see `StoryType.fragmentCap`. A single number
    /// to change here updates both places at once.
    static let freeTierFragmentCap = 5

    /// Cap on cover-art generation calls per story, across "Regenerate
    /// from Story" and "Upload a Photo" combined (see
    /// `Story.coverArtGenerationCount`) — image generation is priced and
    /// timed very differently from text, and unlike a fragment there's no
    /// natural stopping point the reader runs into on their own, so this
    /// exists to bound worst-case per-story cost the same way the
    /// fragment cap does for text. Applies to every plan that includes
    /// cover art at all (Free has none, so this doesn't apply there —
    /// see `PlanCatalog`). Enforced by
    /// `AppState.guardCoverArtCapNotReached(for:)`, called before every
    /// generation attempt, with `CoverArtEditorSheet` also disabling the
    /// generate controls once reached — same two-layer pattern as the
    /// fragment cap.
    ///
    /// Brought down from 3 to 1 per Matt's own call: the app now
    /// optimizes around exactly one generation per story (no retries) to
    /// keep the Cover Art Only plan's real cost competitive — worst case
    /// and best case are now the SAME number for cover art, unlike text
    /// generation. Matt may want to bring retries back later, which is
    /// exactly why this stays a named constant rather than a hardcoded
    /// `1` sprinkled through the UI/gating code — raising it again is
    /// still a one-line change. THIS is the one number to change if
    /// worst-case cover-art cost needs to move either direction when
    /// finalizing pricing — every downstream user of it
    /// (`CoverArtEditorSheet`'s counter/warning text, `AppState`'s cap
    /// error message, the pricing spreadsheet's "Cover Art Only" modeling,
    /// which mirrors this exact per-story generation count via its own
    /// `Cost Model!B16`) reads it live, so nothing else in the app or the
    /// spreadsheet needs to change by hand to match a new value here.
    static let maxCoverArtGenerationsPerStory = 1

    /// Whether "New Cover Art"'s photo-based path — "From a Photo" in the
    /// source picker, `CoverArtEditorSheet`'s `PhotosPicker` flow,
    /// `AppState.generateCoverArtPreview(for:usingPhoto:)`, and both
    /// providers' `generateCoverArt(context:referencePhoto:)` — is offered
    /// to the reader. `false` for the 1.0 release, per Matt: cover art
    /// ships with "From the Story" only. None of that code was removed —
    /// only `CoverArtEditorSheet.coverSourcePickerActive` reads this, to
    /// decide whether to show the "From the Story" / "From a Photo"
    /// segmented picker at all; with it hidden, `coverSource` simply never
    /// leaves its default `.story`, so the whole "From a Photo" branch
    /// (and everything it calls) stays fully in place, just unreachable
    /// from the UI. Flip back to `true` to bring the option back in a
    /// later release — no other change needed.
    static let coverArtPhotoUploadEnabled = false

    /// "Use yourself as the hero" (design: `design/hero-myself-selfie-v1.md`): the My Profile screen (first name and a
    /// camera selfie, kept on the phone only), the "Someone else | Myself" control on the story setup screens, and a
    /// cover painted from the reader's selfie when the hero is Myself. ON for 1.3. Set to false to hide all of it: the
    /// profile sheet, the Settings row, the setup control and the selfie in cover art (stories already marked as
    /// Myself then simply get the normal cover). The selfie comes from the camera only, never the photo library, so
    /// readers are not nudged toward putting arbitrary people's photos in a story.
    static let heroSelfEnabled = true

    /// "Surprise Me" (design: `design/surprise-me-design-v1.md`): a story started in one tap from a bundled pick, from the New
    /// Story screen and from the Surprise Me tab in CarPlay, with a Settings screen for which genres it picks from. Set to
    /// false to hide all of it (the New Story rows, the Settings row and the CarPlay tab).
    static let surpriseMeEnabled = true

    /// Hard per-call ceiling on `max_output_tokens` (reasoning + visible
    /// text combined), sent on every OpenAI Responses API request — the
    /// circuit breaker against a single call running away: a reasoning
    /// model that gets stuck in a bad reasoning trace for one call, rather
    /// than producing a final answer, otherwise has no cap on how many
    /// tokens (and how much latency/cost) that one call can burn before it
    /// finally gives up or hits the model's own context limit.
    ///
    /// Derived from Matt's real worst-case test run (“Test Run Data” on
    /// the pricing spreadsheet — 32 real Responses API calls: the
    /// original 15-fragment generation plus every fragment changed once).
    /// The single largest call actually observed was 1,277 output tokens
    /// (“Change This Part of the Story — Fragment 1”, 880 of those
    /// reasoning tokens); the next largest was 1,189 (a chapter-transition
    /// call, flagged in that data as unusually large already); the other
    /// 30 calls average 572. 8,000 is roughly 6x that real observed peak —
    /// comfortable headroom for Novel Writer's 32-fragment tier (untested
    /// at real scale — see the Read Me tab) and for bumping
    /// `reasoningEffort` above `medium` on a specific call later, while
    /// still cutting off a genuinely pathological call at a small fraction
    /// of what an uncapped reasoning loop could otherwise reach. At Sol's
    /// $30/million-output-token rate (`TokenCostEstimator
    /// .outputRatePerMillionUSD`), even hitting this ceiling outright costs
    /// at most $0.24 for that one call.
    static let maxOutputTokensPerOpenAICall = 8000

    /// Hard per-call ceiling on how many tokens the on-device MLX model
    /// (`MLXStoryTextGenerationService`) may generate for its STORY call
    /// specifically -- the Local/Microfiction counterpart to
    /// `maxOutputTokensPerOpenAICall` above, but doing a different job.
    /// That one is a circuit breaker against a RARE pathological reasoning
    /// loop; this one guards against something ordinary and already
    /// observed: a ~1B on-device model doesn't reliably stop where a
    /// prompt asks it to. A real on-device Gemma 3 1B run (Sept 2026) kept
    /// going and wrote a whole second, unrequested story beat past where
    /// it should have stopped -- see `MLXStoryTextGenerationService
    /// .stripEndSentinel(_:)`'s own doc comment for the layered defenses
    /// against that now in place. This cap bounds how much that kind of
    /// runaway can cost in latency and generation time even when it
    /// happens, without cutting off a genuine, well-formed reply: 500
    /// tokens comfortably covers 1-3 short paragraphs of story prose and
    /// an optional short chapter title, with real headroom to spare, while
    /// still landing well short of a full second beat.
    ///
    /// Story generation and suggestions generation are now two SEPARATE
    /// local model calls (see `MLXStoryTextGenerationService`'s own header
    /// comment, point 4) -- this constant covers only the story call;
    /// `maxOutputTokensPerLocalSuggestionsCall` below is the suggestions
    /// call's own, much smaller budget. If you're testing a local model
    /// directly (outside the app, e.g. in Ollama or LM Studio, or via
    /// ../../other/ollama_microfiction_tester.py) to compare against what
    /// the app will actually do, set that tool's own max-tokens/
    /// num_predict option to this same value for the story call so the
    /// comparison is apples to apples.
    static let maxOutputTokensPerLocalCall = 350

    /// Hard per-call ceiling on how many tokens the on-device MLX model
    /// may generate for the SUGGESTIONS call specifically -- see
    /// `MLXStoryTextGenerationService`'s header comment (point 4) for why
    /// story generation and suggestions generation are now two separate
    /// local model calls instead of one combined reply, a design proven
    /// out first against real Ollama output via
    /// ../../other/ollama_microfiction_tester.py before being ported here.
    /// This call only ever needs to produce 3 short, one-sentence ideas,
    /// so it gets its own, much smaller budget than
    /// `maxOutputTokensPerLocalCall` above (which the story call alone now
    /// uses in full) -- sized with real margin above what 3 short
    /// sentences need, in case the model still runs a bit long despite the
    /// prompt asking for brevity.
    static let maxOutputTokensPerLocalSuggestionsCall = 200

    /// Sampling settings for the on-device model's STORY calls (not the
    /// short suggestions call). A mild repetition penalty over the last
    /// `localStoryRepetitionContextSize` tokens, plus nucleus sampling
    /// (`localStoryTopP`), cut the small model's word loops and repeated
    /// sentences. Raise the penalty (e.g. 1.15) if repeats persist; lower
    /// it (e.g. 1.05) or set it to 1.0 if prose turns odd or stilted.
    static let localStoryTopP: Float = 0.9
    /// Top-K sampling for every on-device model call that uses `localStoryTopP`: only the K most likely next
    /// tokens are considered (0 = off, the default). A small value (e.g. 40) trims the odd, unlikely word a
    /// small model sometimes picks; a very small one (e.g. 10) makes the prose plainer and more repetitive.
    /// Applied together with Top-P (both filters apply when both are set).
    static let localStoryTopK: Int = 0
    /// Temperature of the FIRST attempt of an on-device story call in Mode 1 (the prompt-driven mode). Lower
    /// (0.5) is steadier and more repetitive; higher (0.9) is livelier and drifts more. Not used by the short
    /// helper calls (hero gender, places, setting palette), which keep their own values.
    static let localStoryTemperature: Float = 0.7
    /// Temperatures of the 2nd and 3rd attempts of a Mode 1 prefill story piece, used only when the earlier
    /// attempt was rejected (too short, repeated text). Entries beyond `localStoryMaxRetries` are ignored.
    static let localStoryRetryTemperatures: [Float] = [0.9, 1.0]
    /// Temperatures of the 1st, 2nd and 3rd attempts at a template slot in Mode 2 (Advanced Templating). A later
    /// attempt only happens when the earlier reply failed a check, so the first value decides most of the text.
    /// At least one value is needed; the number of values is the number of attempts.
    static let localSlotTemperatures: [Float] = [0.7, 0.9, 1.0]
    static let localStoryRepetitionPenalty: Float = 1.1
    static let localStoryRepetitionContextSize: Int = 64

    /// How many of the most recent story pieces the on-device model is shown
    /// word for word. Every older piece is replaced by a two-sentence recap
    /// (see `MLXStoryTextGenerationService.replayedTurns(from:)`): the ~1B
    /// model copies whatever prose it is shown, so replaying the whole story
    /// made later pieces re-narrate earlier ones. Raise to 2 if continuity
    /// suffers (the model forgets what just happened); it also shrinks the
    /// prompt, which lowers memory use.
    static let localStoryReplayedRecentPieces = 1

    /// Tokens allowed for the new piece in prefill mode (the story
    /// is not written back, so nothing is spent on it).
    static let localStoryPrefillMaxTokens = 450
    /// The model may not end its reply (write its end-of-turn token) before
    /// this many new tokens in prefill mode. With a long story
    /// already in its reply the 1B model otherwise stops after one short
    /// paragraph (pieces shrank 160 -> 92 -> 76 -> 34 words in the Oct 5 run,
    /// and some replies were empty). About 1.35 tokens per word, so 110 is
    /// roughly 80 words. Set to 0 to allow any length.
    static let localStoryPrefillMinTokens = 110

    /// The ending in prefill mode is written one paragraph at a
    /// time (final choice / the choice solves the problem and someone reacts /
    /// calm closing image), each as its own short call that continues the
    /// story plus the paragraphs already written. The 1B model ignored "3
    /// paragraphs of 2 sentences" when asked for the whole ending at once (it
    /// wrote 130 words, new things, and no resolution). Generation for a
    /// paragraph stops once it has this many sentences; nothing is cut from
    /// what the model wrote, the model is just not allowed to keep going.
    static let localEndingSentencesPerParagraph = 2
    /// A story piece stops being written after this many sentences in total
    /// (the idea sentence counts as one). The model otherwise ran to 29
    /// sentences against a prompt asking for 8. Generation just stops at a
    /// sentence end; nothing is cut out of the text afterward.
    static let localStoryMaxSentences = 12

    /// Character-name variety for the on-device model (see
    /// `LocalNameVariety` in LocalLLMGuard.swift). The model keeps reaching
    /// for the same few names ("Silas", "Elara"...). With this on, each story
    /// gets its own random pool of names, each with a gender, that the story
    /// and suggestions prompts tell the model to pick new characters' names
    /// from. Nothing the model writes is changed; if an often-repeated name
    /// still appears, the log says so. Set to false to compare.
    static let localNameVariety = true
    /// How many names go in each story's pool.
    static let localNamePoolSize = 5

    // Retry settings for story pieces. A piece is never repaired, only redone.
    /// A new piece with fewer words than this, or with too many repeated
    /// sentences (below), is retried.
    static let localStoryMinNewWords = 40
    /// A middle piece shorter than this many words in total (the idea and plan
    /// sentences count) is retried: the prompt asks for 130 to 180 words and a
    /// 94-word piece came back in run 7. The best attempt is kept if all fall short.
    static let localStoryMinPieceWords = 110
    /// Retry when at least this share of the new piece's sentences repeat
    /// earlier text. The repeats are never cut out; the call is just redone.
    static let localStoryMaxRepeatShare = 0.4
    /// Extra attempts after the first. Maximum 2.
    static let localStoryMaxRetries = 2

    // MARK: World building (Mode 2, part 1: the `[WORLD]` tag in the templates)

    /// True = a template line holding only `[WORLD]` asks the model for up to `localWorldSentences` sentences about
    /// the world the hero lives in (see `TemplateWorldBuilder`). False = the tag writes nothing. Ignored (nothing is
    /// written) when `localTemplateElaboration` is `.off`.
    static var localWorldBuilding: Bool = true
    /// Hard cap on new tokens for the world-building call (it needs far more room than a slot; 4 sentences are about 90 words).
    static let localWorldMaxTokens = 220
    /// The model may not end its turn before this many new tokens (0 = off).
    static let localWorldMinTokens = 40
    /// Stop once this many sentences are written.
    static let localWorldSentences = 4
    /// Sampling for the world-building call only. These are separate from the story and slot settings above, so the
    /// rest of Mode 1 and Mode 2 are unaffected by changing them.
    static let localWorldTemperature: Float = 1.0
    static let localWorldTopP: Float = 0.95
    static let localWorldTopK: Int = 64
    /// >1 discourages repeating recent tokens; nil = off.
    static let localWorldRepetitionPenalty: Float? = 1.1
    static let localWorldRepetitionContextSize: Int = 64
    /// False (the default) = the world paragraphs are shown to the reader but left out of the text the model sees
    /// when it writes parts 2 to 5 (its background and its "already used" checks), so those parts are written
    /// exactly as before. True = they count as part of the story so far.
    static let localWorldInLaterPrompts = false

    // MARK: Scenery paragraphs (Mode 2, parts 3 to 5: the `[ROAD]`, `[PLACE]` and `[ROADHOME]` tags in the templates)

    /// True = a template line holding only `[ROAD]`, `[PLACE]` or `[ROADHOME]` asks the model for `localScenerySentences` sentences
    /// of scenery (see `TemplateSceneryBuilder`). False = the tags write nothing. Ignored when `localTemplateElaboration` is `.off`.
    static var localSceneryBuilding: Bool = true
    static let localScenerySentences = 3
    static let localSceneryMaxTokens = 170
    static let localSceneryMinTokens = 30

    // MARK: Character development (Mode 2, part 2: the `[HERO]` tag in the templates)

    /// True = a template line holding only `[HERO]` asks the model for up to `localCharacterSentences` sentences of
    /// interesting facts about the hero, using the hero's occupation, place and timeframe (see `TemplateCharacterBuilder`).
    /// False = the tag writes nothing. Ignored (nothing is written) when `localTemplateElaboration` is `.off`.
    static var localCharacterDevelopment: Bool = true
    /// The settings of the character-development call only; separate from the story, slot and world-building settings.
    static let localCharacterMaxTokens = 220
    static let localCharacterMinTokens = 40
    static let localCharacterSentences = 4
    static let localCharacterTemperature: Float = 1.0
    static let localCharacterTopP: Float = 0.95
    static let localCharacterTopK: Int = 64
    /// >1 discourages repeating recent tokens; nil = off.
    static let localCharacterRepetitionPenalty: Float? = 1.1
    static let localCharacterRepetitionContextSize: Int = 64
    /// False (the default) = the character paragraphs are shown to the reader but left out of the text the model sees
    /// when it writes parts 3 to 5, so those parts are written exactly as before. True = they count as part of the story so far.
    static let localCharacterInLaterPrompts = false

    // MARK: Landmarks (Mode 2, all genres: named real places in the Setting box's location; see `TemplateLandmarks`)

    /// Master switch. True = before a story starts, one short model call asks for real, named places in the reader's
    /// location ("Grant Park", "Wacker Drive") and they are used for colour in the world and character paragraphs, the
    /// Mystery and Romance places, and the sights. False = the story is written exactly as before. Ignored (nothing is
    /// asked) when `localTemplateElaboration` is `.off`. Mystery, Romance, Adventure and Horror use only this switch.
    static var localLandmarks: Bool = true
    /// Fantasy and Science Fiction have their own switches (both need `localLandmarks` too). The call is only made when
    /// the Setting box's place looks like a name ("Chicago", "Mars"); turn these off if the lists come back wrong.
    static var localLandmarksFantasy: Bool = true
    static var localLandmarksScifi: Bool = true
    /// True = when no list of real places passes the checks the model is asked to invent plausible names instead.
    /// False = no landmarks in that case.
    static var localLandmarksInvent: Bool = true
    /// The three uses of the list, each with its own switch. Prose: names offered to the world-building and character
    /// prompts. Sights: code-built sights ("the trees of Grant Park") mixed into {sight1}..{sight3}. Places: the
    /// Mystery and Romance places call asks for real, named places (only when the real list passed).
    static var localLandmarkProse: Bool = true
    static var localLandmarkSights: Bool = true
    static var localLandmarkPlaces: Bool = true
    /// How many names to keep (the model is asked for five).
    static let localLandmarkCount = 5
    /// How many of the story's three sights are landmark sights (when there are that many).
    static let localLandmarkSightsPerStory = 2
    /// Token cap for one landmark call and the temperatures of the tries (a low one first: names are facts).
    static let localLandmarkMaxTokens = 70
    static let localLandmarkTemperatures: [Float] = [0.4, 0.8]

    /// Hard ceiling on how much GPU-side scratch memory MLX is allowed to
    /// hold onto, applied ONCE at launch (see `FamilyRoadShowApp`'s
    /// `.onAppear`) via `MLX.GPU.set(cacheLimit:)`/`.set(memoryLimit:)` --
    /// real, documented MLX Swift APIs (the Metal-backed equivalent of
    /// Python mlx.core's own `set_cache_limit`/`set_memory_limit`), not
    /// something this app had ever called before. Found while looking at
    /// a reference Kokoro TTS test app that sets exactly these two
    /// values before any generation happens -- worth borrowing regardless
    /// of Kokoro's own fate, since it's a genuinely untried lever against
    /// the SAME on-device memory-pressure crashes Qwen kept hitting (see
    /// `QwenNarrationEngine`'s header comment): everywhere else in this
    /// app, MLX's cache/active memory has only ever been left to grow on
    /// its own and reclaimed after the fact (`MLX.Memory.clearCache()`,
    /// scattered through `SopranoNarrationEngine`/`QwenNarrationEngine`/
    /// `MLXModelProvider`); this is the first attempt at capping it
    /// up front instead.
    ///
    /// `cacheLimitBytes` is MLX's reclaimable scratch-buffer pool (what
    /// `clearCache()` already frees by hand) -- capping it forces MLX to
    /// actually release buffers back to the system once this ceiling is
    /// hit instead of hoarding them "in case they're needed again."
    /// `memoryLimitBytes` is the harder ceiling on everything MLX has
    /// allocated, active + cached combined; MLX blocks/waits for space
    /// rather than exceeding it. Both values are exactly what the
    /// reference app uses (50MB cache / 900MB total) -- a reasonable
    /// starting point, not a measured-for-this-app number, so these are
    /// `var`s specifically to be hand-tuned across test runs the same
    /// way `streamingIntervalSeconds` was in `QwenNarrationEngine`: watch
    /// `MemoryMetricsLogger`'s CSV (`mlxActiveMB`/`mlxCacheMB`/
    /// `mlxPeakMB`) for whether a given setting helps, hurts (MLX
    /// blocking/stalling for memory it isn't allowed to exceed, visible
    /// as `generation_done`'s `durationSeconds` getting worse), or does
    /// nothing, and adjust. `nil` for either means "don't call that
    /// particular `GPU.set(...)` at all, leave MLX's own default" -- an
    /// easy way to isolate which of the two limits (if either) is doing
    /// anything, without losing the other's setting.
    static var mlxGPUCacheLimitBytes: Int? = 50 * 1024 * 1024
    static var mlxGPUMemoryLimitBytes: Int? = 900 * 1024 * 1024
}

/// One timestamped `[FamilyRoadShow/AudioTiming]` console line, only when `AppConfig.logAudioTimings` is on (and, like every
/// print here, only in a DEBUG build). The time is local, to the millisecond, so the gaps between lines can be read off.
func audioTimingLog(_ message: @autoclosure () -> String) {
    guard AppConfig.logAudioTimings else { return }
    let parts = Calendar.current.dateComponents([.hour, .minute, .second, .nanosecond], from: Date())
    let stamp = String(format: "%02d:%02d:%02d.%03d", parts.hour ?? 0, parts.minute ?? 0, parts.second ?? 0, (parts.nanosecond ?? 0) / 1_000_000)
    print("[FamilyRoadShow/AudioTiming] \(stamp) \(message())")
}

/// Replaces Swift's `print` for the whole app (a function in the app's own module hides the standard library's one with
/// the same signature), so every console line goes through the switches in `AppConfig`: nothing is printed unless this is a
/// DEBUG build AND (`AppConfig.consolePrintsEnabled` or one of the specific log switches is on, or the tests are
/// running). Call `Swift.print` to print unconditionally.
func print(_ items: Any..., separator: String = " ", terminator: String = "\n") {
    #if DEBUG
    guard AppConfig.anyConsoleLoggingOn || ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil else { return }
    Swift.print(items.map { String(describing: $0) }.joined(separator: separator), terminator: terminator)
    #endif
}
