import SwiftUI

/// Settings > About > Licenses. Shows the notices the AI models, the narration
/// voice, the pronunciation dictionary, and the open-source libraries inside
/// Family Road Show require us to show.
///
/// Why each piece is here (see design/licensing-and-attribution-v1.md):
/// - Gemma (Google) is under the Gemma Terms of Use, not an open-source
///   license. Passing it on requires giving users a copy of (or a link to) the
///   terms, the exact "Gemma is provided under and subject to ..." notice, and
///   passing on the use restrictions. The same notice also ships as
///   Resources/Legal/NOTICE.txt.
/// - Kokoro-82M is Apache 2.0: license text plus a note that our copies of the
///   weights were converted.
/// - The CMU Pronouncing Dictionary license requires its notice and
///   disclaimer to be reproduced with binary copies.
/// - MIT and Apache 2.0 libraries require their notices to travel with the app.
struct LicensesView: View {
    private struct Library: Identifiable {
        let name: String
        let author: String
        let license: String
        var id: String { name }
    }

    private static let libraries: [Library] = [
        Library(name: "MLX Swift", author: "ml-explore", license: "MIT"),
        Library(name: "MLX Swift LM", author: "ml-explore", license: "MIT"),
        Library(name: "MLX Audio Swift", author: "Blaizzy and contributors", license: "MIT"),
        Library(name: "EventSource", author: "Mattt", license: "MIT"),
        Library(name: "yyjson", author: "ibireme", license: "MIT"),
        Library(name: "Swift Transformers", author: "Hugging Face", license: "Apache 2.0"),
        Library(name: "Swift HuggingFace", author: "Hugging Face", license: "Apache 2.0"),
        Library(name: "Swift Jinja", author: "Hugging Face", license: "Apache 2.0"),
        Library(name: "KokoroCoreML", author: "kokoro-coreml contributors", license: "Apache 2.0"),
        Library(name: "Swift Collections, Numerics, Crypto, ASN1, Argument Parser", author: "Apple Inc. and the Swift project authors", license: "Apache 2.0"),
    ]

    /// Intro music for Audio Mode (see IntroMusic in Audio/VoiceController.swift). All of it is by Kevin MacLeod under
    /// Creative Commons Attribution 4.0, which requires the title, the author, a link to the source and a link to the
    /// license. The list mirrors other/music-attribution.txt: add a track here whenever one is added to the app.
    private static let musicTracks: [String] = [
        "Deadly Roulette",
        "Classic Horror 1",
        "Phantom from Space",
        "Crusade - Heavy Industry",
        "Procession of the King",
        "Crossing the Chasm",
        "Autumn Day",
        "Take the Lead",
        "Thunderbird",
        "Wagon Wheel",
        "Run Amok",
        "Sing Along with Jim",
    ]

    private static let mitText = """
    MIT License

    Copyright (c) the respective authors listed above

    Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the "Software"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:

    The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.

    THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
    """

    /// A text file from Resources/Legal in the app bundle.
    private static func bundledText(_ name: String) -> String {
        guard let url = Bundle.main.url(forResource: name, withExtension: "txt"),
              let text = try? String(contentsOf: url, encoding: .utf8) else {
            return "The full text is available at the link above."
        }
        return text
    }

    var body: some View {
        SettingsDetailScaffold(title: "Licenses") {
            Text("Family Road Show is built on AI models, open-source software and licensed music. Their notices and licenses are below.")
                .font(.wpSans(13))
                .foregroundStyle(WPColor.inkSoft)

            heading("On-device AI model that writes your Mini Stories")
            DetailCard {
                noticeBlock(
                    title: "Gemma 3 1B",
                    lines: [
                        "Gemma is provided under and subject to the Gemma Terms of Use found at ai.google.dev/gemma/terms.",
                        "Gemma is an open model from Google. Family Road Show includes the Gemma 3 1B instruction-tuned model in a 4-bit quantized format for Apple's MLX (mlx-community/gemma-3-1b-it-qat-4bit). Family Road Show has not modified the model files.",
                        "Your use of the on-device story writer is subject to the Gemma Terms of Use and to Google's Gemma Prohibited Use Policy, which lists uses that are not allowed. Google claims no rights in the stories the model writes; you are responsible for how you use them.",
                    ],
                    links: [
                        ("Gemma Terms of Use", "https://ai.google.dev/gemma/terms"),
                        ("Gemma Prohibited Use Policy", "https://ai.google.dev/gemma/prohibited_use_policy"),
                    ],
                    showDivider: false
                )
            }

            // Short Stories, Long Stories, titles, ending ideas, cover art and the input check
            // run on OpenAI. The model names below must match the ones in the code
            // (OpenAIResponsesStoryTextGenerationService.model, OpenAICoverArtGenerationService.model,
            // OpenAIClient.moderations); update them here and on the website when those change.
            heading("AI model that writes your Short and Long Stories")
            DetailCard {
                noticeBlock(
                    title: "Powered by OpenAI",
                    lines: [
                        "Powered by OpenAI. gpt-6.2-sol API by OpenAI. Short Stories, Long Stories, chapter titles and ending ideas are written by gpt-6.2-sol.",
                        "Cover art pictures are made by gpt-image-2.5-sunburst, API by OpenAI. The description of the picture is written by gpt-6.2-sol.",
                        "What you type or say for a Short Story or Long Story is checked with OpenAI's omni-moderation-latest model before it is used.",
                        "OpenAI is a trademark of OpenAI. Use of OpenAI services is subject to the OpenAI Terms of Use and Usage Policies.",
                    ],
                    links: [
                        ("OpenAI Terms of Use", "https://openai.com/policies/row-terms-of-use/"),
                        ("OpenAI Usage Policies", "https://openai.com/policies/usage-policies/"),
                    ],
                    showDivider: false
                )
            }

            heading("Voice that reads your stories aloud")
            DetailCard {
                noticeBlock(
                    title: "Kokoro-82M",
                    lines: [
                        "Kokoro-82M by hexgrad is licensed under the Apache License, Version 2.0. It is based on the StyleTTS 2 architecture by Yinghao Aaron Li and colleagues (MIT License).",
                        "The Kokoro-82M weights and voice packs in Family Road Show have been converted to MLX and Core ML formats and are modified from the originals.",
                    ],
                    links: [
                        ("Kokoro-82M on Hugging Face", "https://huggingface.co/hexgrad/Kokoro-82M"),
                        ("Apache License 2.0", "https://www.apache.org/licenses/LICENSE-2.0"),
                    ],
                    showDivider: true
                )
                noticeBlock(
                    title: "CMU Pronouncing Dictionary",
                    lines: ["Used to turn words into sounds for narration."],
                    links: [],
                    showDivider: false
                )
                licenseText(Self.bundledText("CMU-Pronouncing-Dictionary-License"))
            }

            heading("Music played before your stories")
            DetailCard {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Music by Kevin MacLeod (incompetech.com)")
                        .font(.wpSans(14.5, weight: .semibold))
                        .foregroundStyle(WPColor.ink)
                    Text("Licensed under Creative Commons: By Attribution 4.0 License.")
                        .font(.wpSans(12.5))
                        .foregroundStyle(WPColor.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(Self.musicTracks, id: \.self) { title in
                        Text("\u{201C}\(title)\u{201D} Kevin MacLeod (incompetech.com)")
                            .font(.wpSans(12.5))
                            .foregroundStyle(WPColor.inkSoft)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if let source = URL(string: "https://incompetech.com/music/royalty-free/music.html") {
                        Link("incompetech.com", destination: source)
                            .font(.wpSans(12.5, weight: .semibold))
                            .tint(WPColor.amberDeep)
                    }
                    if let license = URL(string: "https://creativecommons.org/licenses/by/4.0/") {
                        Link("Creative Commons Attribution 4.0 License", destination: license)
                            .font(.wpSans(12.5, weight: .semibold))
                            .tint(WPColor.amberDeep)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
            }

            heading("Open-source libraries")
            DetailCard {
                ForEach(Array(Self.libraries.enumerated()), id: \.element.id) { index, library in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(library.name)
                            .font(.wpSans(13.5, weight: .semibold))
                            .foregroundStyle(WPColor.ink)
                        Text("\(library.license) License · \(library.author)")
                            .font(.wpSans(12))
                            .foregroundStyle(WPColor.inkFaint)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    if index < Self.libraries.count - 1 {
                        Divider().overlay(WPColor.line)
                    }
                }
            }

            heading("License texts")
            DetailCard {
                DisclosureGroup("MIT License") {
                    licenseText(Self.mitText)
                }
                .padding(16)
                .font(.wpSans(14, weight: .semibold))
                .tint(WPColor.amberDeep)
                Divider().overlay(WPColor.line)
                DisclosureGroup("Apache License, Version 2.0") {
                    licenseText(Self.bundledText("Apache-2.0"))
                }
                .padding(16)
                .font(.wpSans(14, weight: .semibold))
                .tint(WPColor.amberDeep)
            }
        }
    }

    private func heading(_ text: String) -> some View {
        Text(text.uppercased())
            .font(.wpSans(11.5, weight: .semibold))
            .foregroundStyle(WPColor.inkFaint)
            .padding(.top, 4)
    }

    private func noticeBlock(title: String, lines: [String], links: [(String, String)], showDivider: Bool) -> some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                Text(title)
                    .font(.wpSans(14.5, weight: .semibold))
                    .foregroundStyle(WPColor.ink)
                ForEach(lines, id: \.self) { line in
                    Text(line)
                        .font(.wpSans(12.5))
                        .foregroundStyle(WPColor.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                }
                ForEach(links, id: \.0) { link in
                    if let url = URL(string: link.1) {
                        Link(link.0, destination: url)
                            .font(.wpSans(12.5, weight: .semibold))
                            .tint(WPColor.amberDeep)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            if showDivider {
                Divider().overlay(WPColor.line)
            }
        }
    }

    private func licenseText(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 10.5, design: .monospaced))
            .foregroundStyle(WPColor.inkSoft)
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
    }
}
