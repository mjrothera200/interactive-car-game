import SwiftUI
import UIKit

/// What every keepsake layout is drawn from: a finished game's picture and text. Any game can make one (see
/// `KeepsakeContent.make(from:)`), so a new game gets every layout for free.
struct KeepsakeContent {
    var title: String
    /// "Silly Story", shown as a section label ("FEATURE: SILLY STORY").
    var gameTypeName: String
    /// The game's text, one entry per paragraph.
    var paragraphs: [String]
    /// The game's custom cover art, or its default cover when it has none.
    var picture: UIImage?
    /// True when `picture` is the game's own custom cover art (not a default cover).
    var isCustomPicture: Bool
    /// The players' names, for "Starring Matt, Clare and Eleanor".
    var starring: [String]
    /// The trip's name and where it went, for datelines and "Greetings from …".
    var tripName: String?
    var destination: String?
    var date: Date
    /// The text retold for this format by the on-device model (`KeepsakeTextService`), when the format asks for one.
    var retold: String?

    var text: String { paragraphs.joined(separator: "\n\n") }

    /// "Matt, Clare and Eleanor".
    var starringLine: String {
        switch starring.count {
        case 0: return ""
        case 1: return starring[0]
        default: return starring.dropLast().joined(separator: ", ") + " and " + (starring.last ?? "")
        }
    }

    @MainActor
    static func make(from game: RoadGame) -> KeepsakeContent {
        let text = game.chapters.flatMap(\.fragments).map(\.text).joined(separator: "\n\n")
        let paragraphs = text.components(separatedBy: .newlines).map(\.trimmedText).filter { !$0.isEmpty }
        let custom = game.coverImageData.flatMap(UIImage.init(data:))
        let trip = game.tripID.flatMap { TripStore.shared.trip(id: $0) }
        return KeepsakeContent(
            title: game.title,
            gameTypeName: game.gameType.displayName,
            paragraphs: paragraphs,
            picture: custom ?? game.displayCoverImageName.flatMap { UIImage(named: $0) },
            isCustomPicture: custom != nil,
            starring: (game.cast ?? []).filter(\.isPlayer).map(\.name),
            tripName: trip.map(\.name.trimmedText).flatMap { $0.isEmpty ? nil : $0 },
            destination: trip.map(\.to.trimmedText).flatMap { $0.isEmpty ? nil : $0 },
            date: game.createdAt,
            retold: nil
        )
    }

    /// The first paragraphs that fit in `limit` characters, ending on a whole sentence, with "…" when cut. For layouts
    /// with little room (a postcard).
    func shortened(to limit: Int) -> String {
        guard text.count > limit else { return text }
        var result = ""
        for sentence in text.components(separatedBy: ". ") {
            let next = result.isEmpty ? sentence : result + ". " + sentence
            if next.count > limit - 2 { break }
            result = next
        }
        if result.isEmpty { result = String(text.prefix(limit - 1)) }
        return result.hasSuffix(".") || result.hasSuffix("!") || result.hasSuffix("?") ? result + " …" : result + ". …"
    }
}

/// One keepsake format: a single picture that combines the game's cover art and its text (social apps can't take a
/// caption from another app, so the words have to be in the picture). Add a format by adding a `KeepsakeLayout` to
/// `KeepsakeLayouts.all` with a SwiftUI view that draws `KeepsakeContent` at `size`; the Share screen lists it, previews
/// it and shares it with no other changes.
struct KeepsakeLayout: Identifiable {
    let id: String
    let name: String
    /// One line on the Share screen: "A front page with your story as the headline".
    let blurb: String
    let systemImage: String
    /// Drawn at this size in points, saved at `scale` times it.
    let size: CGSize
    var scale: CGFloat = 2
    /// All of the game's text, or a retelling sized for this format (`KeepsakeTextService`).
    var textNeed: KeepsakeTextNeed = .full
    let draw: @MainActor (KeepsakeContent) -> AnyView

    /// The finished picture, or nil if the system couldn't draw it.
    @MainActor
    func render(_ content: KeepsakeContent, scale: CGFloat? = nil) -> UIImage? {
        let renderer = ImageRenderer(content: draw(content)
            .frame(width: size.width, height: size.height)
            .environment(\.colorScheme, .light))
        renderer.scale = scale ?? self.scale
        return renderer.uiImage
    }
}

enum KeepsakeLayouts {
    /// Every format, in the order the Share screen lists them.
    static let all: [KeepsakeLayout] = [gazette, magazine, postcard, moviePoster, tradingCard, comicStrip, tvListing, travelJournal]

    static let gazette = KeepsakeLayout(
        id: "gazette", name: "Road Show Gazette", blurb: "A newspaper front page with your game as the headline story",
        systemImage: "newspaper", size: CGSize(width: 600, height: 900),
        draw: { AnyView(GazetteKeepsakeView(content: $0)) })

    static let magazine = KeepsakeLayout(
        id: "magazine", name: "Magazine Feature", blurb: "A glossy feature page with a big picture and a drop cap",
        systemImage: "book.pages", size: CGSize(width: 600, height: 800),
        draw: { AnyView(MagazineKeepsakeView(content: $0)) })

    static let postcard = KeepsakeLayout(
        id: "postcard", name: "Postcard", blurb: "Greetings from your trip, with the story as the note on the back",
        systemImage: "envelope", size: CGSize(width: 900, height: 600),
        textNeed: .retold(KeepsakeRetelling(
            instruction: "Write a postcard note about this story from {starring}, in three or four short sentences and under 70 words. Retell only the funniest moments in your own words, keep the characters' names, and write as \"we\", never \"I\". Answer with the note only.",
            prefill: "Dear friends,",
            wordRange: 15...85,
            fallbackCharacters: 900)),
        draw: { AnyView(PostcardKeepsakeView(content: $0)) })

    static let moviePoster = KeepsakeLayout(
        id: "movie-poster", name: "Movie Poster", blurb: "Your game as a blockbuster, with a tagline and the players' names in lights",
        systemImage: "film", size: CGSize(width: 600, height: 900),
        textNeed: .retold(KeepsakeRetelling(
            instruction: "Write the words for a movie poster about this story. First a short, exciting tagline of under 10 words. Then one sentence that tells what the movie is about without giving away the ending. Keep the characters' names. Under 40 words in all. Answer with the two sentences only.",
            prefill: "This summer,",
            wordRange: 8...45,
            maxTokens: 80,
            fallbackCharacters: 180)),
        draw: { AnyView(MoviePosterKeepsakeView(content: $0)) })

    static let tradingCard = KeepsakeLayout(
        id: "trading-card", name: "Trading Card", blurb: "A collector's card with the picture, the trip stats and a short legend",
        systemImage: "rectangle.portrait.on.rectangle.portrait", size: CGSize(width: 600, height: 840),
        textNeed: .retold(KeepsakeRetelling(
            instruction: "Write the short story printed on a collector's trading card about this story, in two short sentences and under 40 words. Retell the funniest moment in your own words and keep the characters' names. Answer with the two sentences only.",
            prefill: "Legend has it",
            wordRange: 10...50,
            maxTokens: 80,
            fallbackCharacters: 240)),
        draw: { AnyView(TradingCardKeepsakeView(content: $0)) })

    static let comicStrip = KeepsakeLayout(
        id: "comic-strip", name: "Comic Page", blurb: "Four comic panels, each with a caption that tells part of the story",
        systemImage: "square.grid.2x2", size: CGSize(width: 600, height: 900),
        textNeed: .retold(KeepsakeRetelling(
            instruction: "Retell this story as the captions of a comic strip with four panels: exactly four short sentences, one for each panel, in order from beginning to end, each under 15 words. Keep the characters' names. Answer with the four sentences only.",
            prefill: "It all started when",
            wordRange: 16...65,
            maxTokens: 110,
            fallbackCharacters: 360)),
        draw: { AnyView(ComicStripKeepsakeView(content: $0)) })

    static let tvListing = KeepsakeLayout(
        id: "tv-listing", name: "TV Listing", blurb: "Tonight's TV listings, with your game as the big show at eight",
        systemImage: "tv", size: CGSize(width: 600, height: 900),
        textNeed: .retold(KeepsakeRetelling(
            instruction: "Write the TV listing for tonight's episode about this story, like a 1970s TV guide, in two or three sentences and 40 to 70 words. Keep the characters' names and don't give away the ending. Answer with the listing only.",
            prefill: "Tonight,",
            wordRange: 25...80,
            maxTokens: 130,
            fallbackCharacters: 420)),
        draw: { AnyView(TVListingKeepsakeView(content: $0)) })

    static let travelJournal = KeepsakeLayout(
        id: "travel-journal", name: "Travel Journal", blurb: "A page from the trip diary, with the picture taped in",
        systemImage: "book.closed", size: CGSize(width: 600, height: 900),
        textNeed: .retold(KeepsakeRetelling(
            instruction: "Write a diary entry about this story as if {starring} lived it, using \"I\" and \"we\", in five or six sentences and 80 to 140 words. Retell the funniest moments in your own words and keep the characters' names. Answer with the diary entry only.",
            prefill: "Dear diary, today",
            wordRange: 50...150,
            maxTokens: 220,
            fallbackCharacters: 700)),
        draw: { AnyView(TravelJournalKeepsakeView(content: $0)) })
}

// MARK: - Shared bits

private enum KeepsakeInk {
    static let paper = Color(hex: "#F6F0E1")
    static let newsprint = Color(hex: "#EFE7D2")
    static let ink = Color(hex: "#1E1712")
    static let soft = Color(hex: "#5A4C40")
    static let tangerine = Color(hex: "#B03B18")
    static let teal = Color(hex: "#16716F")
    static let gold = Color(hex: "#F0B53C")
    static let studio = Color(hex: "#18201F")
}

private struct KeepsakePicture: View {
    let image: UIImage?
    var body: some View {
        if let image {
            Image(uiImage: image).resizable().aspectRatio(contentMode: .fill)
        } else {
            LinearGradient(colors: [KeepsakeInk.tangerine, KeepsakeInk.gold], startPoint: .top, endPoint: .bottom)
        }
    }
}

/// The paragraphs split into `count` columns of about the same length, never breaking a paragraph.
private func columns(_ paragraphs: [String], count: Int) -> [String] {
    let total = paragraphs.reduce(0) { $0 + $1.count }
    var result: [[String]] = [[]]
    var running = 0
    for p in paragraphs {
        if running >= total * result.count / count, result.count < count, !(result.last?.isEmpty ?? true) { result.append([]) }
        result[result.count - 1].append(p)
        running += p.count
    }
    while result.count < count { result.append([]) }
    return result.map { $0.joined(separator: "\n\n") }
}

private let signature = "Made with Family Road Show"

// MARK: - Road Show Gazette

/// A front page: masthead, dateline, the title as the headline, the cover art as the lead photo with a "Starring"
/// caption, and the whole game in two columns.
struct GazetteKeepsakeView: View {
    let content: KeepsakeContent

    private var dateline: String {
        let f = DateFormatter()
        f.dateFormat = "EEEE, MMMM d, yyyy"
        return f.string(from: content.date)
    }

    var body: some View {
        VStack(spacing: 0) {
            Text("The Road Show Gazette")
                .font(.custom("Didot-Bold", size: 46))
                .foregroundStyle(KeepsakeInk.ink)
                .lineLimit(1).minimumScaleFactor(0.6)
                .padding(.top, 22)
            Rectangle().fill(KeepsakeInk.ink).frame(height: 2.5).padding(.top, 8)
            HStack {
                Text("Vol. 1 · Late Edition")
                Spacer()
                Text(dateline)
                Spacer()
                Text(content.tripName.map { "Reporting from \($0)" } ?? "Family Edition")
            }
            .font(.system(size: 10.5, weight: .semibold, design: .serif))
            .foregroundStyle(KeepsakeInk.soft)
            .lineLimit(1).minimumScaleFactor(0.7)
            .padding(.vertical, 5)
            Rectangle().fill(KeepsakeInk.ink).frame(height: 1)

            Text(content.title)
                .font(.custom("Didot-Bold", size: 40))
                .foregroundStyle(KeepsakeInk.ink)
                .multilineTextAlignment(.center)
                .lineLimit(2).minimumScaleFactor(0.55)
                .padding(.top, 14)

            KeepsakePicture(image: content.picture)
                .frame(width: 556, height: 300)
                .clipped()
                .grayscale(0.15)
                .overlay(Rectangle().stroke(KeepsakeInk.ink, lineWidth: 1))
                .padding(.top, 12)
            if !content.starring.isEmpty {
                Text("Starring \(content.starringLine). \(content.gameTypeName) staff photo.")
                    .font(.system(size: 10.5, design: .serif).italic())
                    .foregroundStyle(KeepsakeInk.soft)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 4)
            }

            HStack(alignment: .top, spacing: 16) {
                ForEach(Array(columns(content.paragraphs, count: 2).enumerated()), id: \.offset) { _, column in
                    Text(column)
                        .font(.system(size: 12.5, design: .serif))
                        .foregroundStyle(KeepsakeInk.ink)
                        .lineSpacing(1.5)
                        .minimumScaleFactor(0.55)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
            }
            .overlay(Rectangle().fill(KeepsakeInk.ink.opacity(0.4)).frame(width: 0.75))
            .padding(.top, 12)

            Rectangle().fill(KeepsakeInk.ink).frame(height: 1)
            Text(signature)
                .font(.system(size: 10, weight: .bold, design: .serif))
                .tracking(1)
                .foregroundStyle(KeepsakeInk.tangerine)
                .padding(.vertical, 8)
        }
        .padding(.horizontal, 22)
        .background(KeepsakeInk.newsprint)
    }
}

// MARK: - Magazine feature

/// A feature page: the cover art across the top with the title over it, a "Starring" deck, and the game set in two
/// columns with a drop cap.
struct MagazineKeepsakeView: View {
    let content: KeepsakeContent

    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .bottomLeading) {
                KeepsakePicture(image: content.picture)
                    .frame(width: 600, height: 380)
                    .clipped()
                LinearGradient(colors: [.clear, KeepsakeInk.studio.opacity(0.85)], startPoint: .center, endPoint: .bottom)
                VStack(alignment: .leading, spacing: 4) {
                    Text("ROAD SHOW · FEATURE · \(content.gameTypeName.uppercased())")
                        .font(.custom("AvenirNextCondensed-DemiBold", size: 12))
                        .tracking(2)
                        .foregroundStyle(KeepsakeInk.gold)
                    Text(content.title)
                        .font(.custom("AvenirNextCondensed-Heavy", size: 44))
                        .foregroundStyle(.white)
                        .lineLimit(2).minimumScaleFactor(0.5)
                }
                .padding(22)
            }
            .frame(width: 600, height: 380)

            VStack(alignment: .leading, spacing: 10) {
                if !content.starring.isEmpty {
                    Text("Starring \(content.starringLine)")
                        .font(.system(size: 15, weight: .semibold, design: .serif).italic())
                        .foregroundStyle(KeepsakeInk.teal)
                }
                HStack(alignment: .top, spacing: 18) {
                    ForEach(Array(columns(content.paragraphs, count: 2).enumerated()), id: \.offset) { index, column in
                        Group {
                            if index == 0, let first = column.first {
                                Text(String(first)).font(.custom("Didot-Bold", size: 34)).foregroundStyle(KeepsakeInk.tangerine)
                                + Text(column.dropFirst()).font(.system(size: 12, design: .serif)).foregroundStyle(KeepsakeInk.ink)
                            } else {
                                Text(column).font(.system(size: 12, design: .serif)).foregroundStyle(KeepsakeInk.ink)
                            }
                        }
                        .lineSpacing(1.5)
                        .minimumScaleFactor(0.55)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    }
                }
                HStack {
                    Rectangle().fill(KeepsakeInk.tangerine).frame(width: 40, height: 3)
                    Spacer()
                    Text(signature.uppercased())
                        .font(.custom("AvenirNextCondensed-DemiBold", size: 10))
                        .tracking(1.5)
                        .foregroundStyle(KeepsakeInk.soft)
                }
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 16)
        }
        .background(KeepsakeInk.paper)
    }
}

// MARK: - Postcard

/// A postcard laid open: the cover art on the left with "Greetings from …", the note on the right in handwriting, a
/// stamp and an address. The note is the game's text, cut to fit at a whole sentence.
struct PostcardKeepsakeView: View {
    let content: KeepsakeContent

    private var greetingPlace: String { content.destination ?? content.tripName ?? "the Road" }

    var body: some View {
        HStack(spacing: 0) {
            ZStack(alignment: .bottomLeading) {
                KeepsakePicture(image: content.picture)
                    .frame(width: 430, height: 600)
                    .clipped()
                VStack(alignment: .leading, spacing: 0) {
                    Text("Greetings from")
                        .font(.custom("Noteworthy-Bold", size: 24))
                        .foregroundStyle(.white)
                    Text(greetingPlace)
                        .font(.custom("AvenirNextCondensed-Heavy", size: 46))
                        .foregroundStyle(KeepsakeInk.gold)
                        .lineLimit(2).minimumScaleFactor(0.5)
                        .shadow(color: .black.opacity(0.6), radius: 3, y: 2)
                }
                .padding(20)
                .background(LinearGradient(colors: [.clear, .black.opacity(0.55)], startPoint: .top, endPoint: .bottom))
            }
            .frame(width: 430, height: 600)

            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(content.title)
                        .font(.custom("Noteworthy-Bold", size: 20))
                        .foregroundStyle(KeepsakeInk.tangerine)
                        .lineLimit(2).minimumScaleFactor(0.6)
                    Text(content.retold ?? content.shortened(to: 900))
                        .font(.custom("Noteworthy-Light", size: content.retold == nil ? 15 : 19))
                        .foregroundStyle(KeepsakeInk.ink)
                        .minimumScaleFactor(0.6)
                        .frame(maxHeight: .infinity, alignment: .topLeading)
                    if !content.starring.isEmpty {
                        Text("Love, \(content.starringLine)")
                            .font(.custom("Noteworthy-Bold", size: 16))
                            .foregroundStyle(KeepsakeInk.teal)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Rectangle().fill(KeepsakeInk.soft.opacity(0.4)).frame(width: 1)

                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        Spacer()
                        VStack(spacing: 2) {
                            Image(systemName: "steeringwheel").font(.system(size: 30, weight: .bold))
                            Text("ROAD SHOW").font(.custom("AvenirNextCondensed-Heavy", size: 10))
                        }
                        .foregroundStyle(KeepsakeInk.tangerine)
                        .frame(width: 70, height: 84)
                        .background(KeepsakeInk.gold.opacity(0.35))
                        .overlay(Rectangle().stroke(KeepsakeInk.tangerine, style: StrokeStyle(lineWidth: 2, dash: [4, 3])))
                    }
                    Spacer()
                    ForEach(["The Family Fridge", "Kitchen, Home Sweet Home", "Anywhere, USA"], id: \.self) { line in
                        Text(line)
                            .font(.custom("Noteworthy-Light", size: 14))
                            .foregroundStyle(KeepsakeInk.ink)
                            .padding(.bottom, 4)
                            .overlay(Rectangle().fill(KeepsakeInk.soft.opacity(0.5)).frame(height: 1), alignment: .bottom)
                            .padding(.bottom, 14)
                    }
                    Spacer()
                    Text(signature)
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(KeepsakeInk.soft)
                }
                .frame(width: 150)
            }
            .padding(22)
            .frame(width: 470, height: 600)
            .background(KeepsakeInk.paper)
        }
    }
}

// MARK: - Shared text helpers

/// The text split into sentences (after ".", "!" or "?"), each kept with its mark.
private func sentences(_ text: String) -> [String] {
    var result: [String] = []
    var current = ""
    for ch in text {
        current.append(ch)
        if ".!?".contains(ch) {
            let s = current.trimmingCharacters(in: .whitespaces)
            // A sentence needs a letter, so a stray "1." or "…" isn't one.
            if s.contains(where: \.isLetter) { result.append(s) }
            current = ""
        }
    }
    let rest = current.trimmingCharacters(in: .whitespaces)
    if rest.contains(where: \.isLetter) { result.append(rest) }
    return result
}

/// The retold text, or the game's own text cut to `limit` when there is none.
private func keepsakeWords(_ content: KeepsakeContent, limit: Int) -> String {
    content.retold ?? content.shortened(to: limit)
}

private func keepsakeDate(_ date: Date, _ format: String) -> String {
    let f = DateFormatter()
    f.dateFormat = format
    return f.string(from: date)
}

// MARK: - Movie poster

/// A one-sheet: the cover art fills the page, the tagline over the top, the title big at the bottom, the players'
/// names above it, and a billing block in thin condensed type.
struct MoviePosterKeepsakeView: View {
    let content: KeepsakeContent

    private var lines: [String] { sentences(keepsakeWords(content, limit: 180)) }
    private var tagline: String { lines.first ?? "" }
    private var pitch: String { lines.dropFirst().joined(separator: " ") }

    var body: some View {
        ZStack {
            KeepsakePicture(image: content.picture)
                .frame(width: 600, height: 900)
                .clipped()
            VStack(spacing: 0) {
                LinearGradient(colors: [.black.opacity(0.75), .clear], startPoint: .top, endPoint: .bottom).frame(height: 240)
                Spacer()
                LinearGradient(colors: [.clear, .black.opacity(0.9)], startPoint: .top, endPoint: .bottom).frame(height: 460)
            }

            VStack(spacing: 0) {
                Text("THE ROAD SHOW PRESENTS")
                    .font(.custom("AvenirNextCondensed-DemiBold", size: 13))
                    .tracking(4)
                    .foregroundStyle(KeepsakeInk.gold)
                    .padding(.top, 30)
                Text(tagline)
                    .font(.system(size: 22, weight: .semibold, design: .serif).italic())
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .lineLimit(3).minimumScaleFactor(0.6)
                    .padding(.horizontal, 40)
                    .padding(.top, 14)
                    .shadow(color: .black.opacity(0.6), radius: 4, y: 2)

                Spacer()

                if !content.starring.isEmpty {
                    Text(content.starring.map { $0.uppercased() }.joined(separator: "   "))
                        .font(.custom("AvenirNextCondensed-Bold", size: 20))
                        .tracking(3)
                        .foregroundStyle(.white)
                        .lineLimit(1).minimumScaleFactor(0.5)
                        .padding(.horizontal, 30)
                }
                Text(content.title.uppercased())
                    .font(.custom("Futura-CondensedExtraBold", size: 64))
                    .foregroundStyle(KeepsakeInk.gold)
                    .multilineTextAlignment(.center)
                    .lineLimit(3).minimumScaleFactor(0.4)
                    .shadow(color: KeepsakeInk.tangerine.opacity(0.9), radius: 0, x: 3, y: 3)
                    .padding(.horizontal, 28)
                    .padding(.top, 6)
                if !pitch.isEmpty {
                    Text(pitch)
                        .font(.system(size: 15, design: .serif))
                        .foregroundStyle(.white.opacity(0.9))
                        .multilineTextAlignment(.center)
                        .lineLimit(3).minimumScaleFactor(0.6)
                        .padding(.horizontal, 50)
                        .padding(.top, 10)
                }
                Text(billing)
                    .font(.custom("AvenirNextCondensed-UltraLight", size: 13))
                    .foregroundStyle(.white.opacity(0.85))
                    .multilineTextAlignment(.center)
                    .lineLimit(3).minimumScaleFactor(0.6)
                    .padding(.horizontal, 40)
                    .padding(.top, 18)
                Text("NOW PLAYING IN THE BACK SEAT · \(keepsakeDate(content.date, "MMMM d, yyyy").uppercased())")
                    .font(.custom("AvenirNextCondensed-Bold", size: 14))
                    .tracking(2)
                    .foregroundStyle(KeepsakeInk.gold)
                    .lineLimit(1).minimumScaleFactor(0.6)
                    .padding(.top, 12)
                Text(signature)
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.6))
                    .padding(.top, 8)
                    .padding(.bottom, 18)
            }
        }
        .frame(width: 600, height: 900)
        .background(KeepsakeInk.studio)
    }

    private var billing: String {
        var parts = ["A FAMILY ROAD SHOW PRODUCTION"]
        if !content.starring.isEmpty { parts.append("STARRING \(content.starringLine.uppercased())") }
        if let place = content.destination ?? content.tripName { parts.append("FILMED ON LOCATION IN \(place.uppercased())") }
        parts.append("A \(content.gameTypeName.uppercased()) PICTURE")
        return parts.joined(separator: "  ·  ")
    }
}

// MARK: - Trading card

/// A collector's card: gold border, the title on a banner, the cover art in a frame, a stats bar (trip, players,
/// year) and the short legend.
struct TradingCardKeepsakeView: View {
    let content: KeepsakeContent

    private var cardNumber: String {
        String(format: "No. %03d", Calendar.current.ordinality(of: .day, in: .year, for: content.date) ?? 1)
    }

    var body: some View {
        VStack(spacing: 0) {
            Text(content.title.uppercased())
                .font(.custom("AvenirNextCondensed-Heavy", size: 34))
                .foregroundStyle(.white)
                .lineLimit(2).minimumScaleFactor(0.5)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .padding(.horizontal, 16)
                .background(KeepsakeInk.tangerine)
                .overlay(Rectangle().stroke(KeepsakeInk.gold, lineWidth: 3))

            KeepsakePicture(image: content.picture)
                .frame(width: 508, height: 360)
                .clipped()
                .overlay(Rectangle().stroke(KeepsakeInk.gold, lineWidth: 4))
                .padding(.top, 14)

            if !content.starring.isEmpty {
                Text("Starring \(content.starringLine)")
                    .font(.custom("AvenirNextCondensed-DemiBoldItalic", size: 19))
                    .foregroundStyle(KeepsakeInk.gold)
                    .lineLimit(1).minimumScaleFactor(0.6)
                    .padding(.top, 10)
            }

            HStack(spacing: 8) {
                stat("TRIP", content.tripName ?? "Anywhere")
                stat("PLAYERS", "\(max(content.starring.count, 1))")
                stat("YEAR", keepsakeDate(content.date, "yyyy"))
            }
            .padding(.top, 10)

            Text(keepsakeWords(content, limit: 240))
                .font(.system(size: 15, design: .serif))
                .foregroundStyle(KeepsakeInk.ink)
                .multilineTextAlignment(.leading)
                .lineSpacing(2)
                .minimumScaleFactor(0.6)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(14)
                .background(KeepsakeInk.paper)
                .overlay(Rectangle().stroke(KeepsakeInk.gold, lineWidth: 2))
                .padding(.top, 10)

            HStack {
                Text(cardNumber)
                Spacer()
                Text("ROAD SHOW · SERIES 1")
                Spacer()
                Text(content.gameTypeName.uppercased())
            }
            .font(.custom("AvenirNextCondensed-Bold", size: 12))
            .tracking(1)
            .foregroundStyle(KeepsakeInk.gold)
            .padding(.top, 10)
        }
        .padding(22)
        .background(KeepsakeInk.teal)
        .clipShape(RoundedRectangle(cornerRadius: 22))
        .overlay(RoundedRectangle(cornerRadius: 22).stroke(KeepsakeInk.gold, lineWidth: 10))
        .padding(10)
        .background(KeepsakeInk.studio)
    }

    private func stat(_ label: String, _ value: String) -> some View {
        VStack(spacing: 1) {
            Text(label)
                .font(.custom("AvenirNextCondensed-DemiBold", size: 10))
                .tracking(1.5)
                .foregroundStyle(KeepsakeInk.soft)
            Text(value)
                .font(.custom("AvenirNextCondensed-Heavy", size: 18))
                .foregroundStyle(KeepsakeInk.ink)
                .lineLimit(1).minimumScaleFactor(0.5)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .background(KeepsakeInk.gold)
        .clipShape(RoundedRectangle(cornerRadius: 6))
    }
}

// MARK: - Comic page

/// A comic page: the title in a banner, then four panels in a grid. Each panel shows a different close-up of the cover
/// art (the first shows all of it) with one sentence of the retold story in a caption box.
struct ComicStripKeepsakeView: View {
    let content: KeepsakeContent

    /// Four captions: the retold sentences, extras folded into the last panel.
    private var captions: [String] {
        var lines = sentences(keepsakeWords(content, limit: 360))
        if lines.count > 4 { lines = Array(lines.prefix(3)) + [lines.dropFirst(3).joined(separator: " ")] }
        while lines.count < 4 { lines.append("") }
        return lines
    }

    /// How each panel crops the picture: zoom and the corner it zooms toward.
    private static let crops: [(CGFloat, UnitPoint)] = [(1.0, .center), (1.7, .topLeading), (1.9, .trailing), (1.5, .bottom)]
    private static let sounds = ["", "ZOOM!", "WHOA!", "TA-DA!"]

    var body: some View {
        VStack(spacing: 12) {
            VStack(spacing: 2) {
                Text("THE ROAD SHOW COMICS")
                    .font(.custom("AvenirNextCondensed-Heavy", size: 13))
                    .tracking(3)
                    .foregroundStyle(KeepsakeInk.tangerine)
                Text(content.title)
                    .font(.custom("ChalkboardSE-Bold", size: 34))
                    .foregroundStyle(KeepsakeInk.ink)
                    .lineLimit(2).minimumScaleFactor(0.5)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(KeepsakeInk.gold)
            .overlay(Rectangle().stroke(KeepsakeInk.ink, lineWidth: 4))

            let caps = captions
            VStack(spacing: 12) {
                HStack(spacing: 12) { panel(0, caps[0]); panel(1, caps[1]) }
                HStack(spacing: 12) { panel(2, caps[2]); panel(3, caps[3]) }
            }

            HStack {
                if !content.starring.isEmpty {
                    Text("Starring \(content.starringLine)")
                        .font(.custom("ChalkboardSE-Regular", size: 14))
                        .foregroundStyle(KeepsakeInk.ink)
                        .lineLimit(1).minimumScaleFactor(0.6)
                }
                Spacer()
                Text(signature)
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(KeepsakeInk.soft)
            }
        }
        .padding(20)
        .frame(width: 600, height: 900)
        .background(Color.white)
    }

    private func panel(_ index: Int, _ caption: String) -> some View {
        let (zoom, anchor) = Self.crops[index]
        return GeometryReader { geo in
            ZStack(alignment: .topLeading) {
                KeepsakePicture(image: content.picture)
                    .frame(width: geo.size.width, height: geo.size.height)
                    .scaleEffect(zoom, anchor: anchor)
                    .frame(width: geo.size.width, height: geo.size.height)
                    .clipped()
                if !caption.isEmpty {
                    Text(caption)
                        .font(.custom("ChalkboardSE-Regular", size: 14))
                        .foregroundStyle(KeepsakeInk.ink)
                        .lineLimit(5).minimumScaleFactor(0.6)
                        .padding(8)
                        .background(Color(hex: "#FFF4B0"))
                        .overlay(Rectangle().stroke(KeepsakeInk.ink, lineWidth: 2))
                        .padding(8)
                }
                if !Self.sounds[index].isEmpty {
                    Text(Self.sounds[index])
                        .font(.custom("AvenirNextCondensed-Heavy", size: 26))
                        .foregroundStyle(KeepsakeInk.gold)
                        .shadow(color: KeepsakeInk.tangerine, radius: 0, x: 2, y: 2)
                        .rotationEffect(.degrees(-10))
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                        .padding(12)
                }
            }
        }
        .overlay(Rectangle().stroke(KeepsakeInk.ink, lineWidth: 4))
    }
}

// MARK: - TV listing

/// A 1970s TV listings page for the evening of the game: a few made-up shows around it, and the game as the boxed
/// highlight at 8:00 with its picture, title and the retold episode summary.
struct TVListingKeepsakeView: View {
    let content: KeepsakeContent

    private static let before: [(String, String, String, String)] = [
        ("7:00", "4", "EVENING NEWS", "Weather, sports and a report on a very large pumpkin."),
        ("7:30", "9", "GUESS THE GROCERIES", "Two families try to name the price of a cart of groceries."),
    ]
    private static let after: [(String, String, String, String)] = [
        ("9:00", "2", "MOVIE: \"The Long Way Home\"", "A lost dog finds its way home across three states. (1974) Two hours."),
        ("11:00", "4", "LATE NEWS", "Headlines, weather and tomorrow's school lunch menu."),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text("ROAD SHOW TV")
                    .font(.custom("Futura-CondensedExtraBold", size: 44))
                    .foregroundStyle(.white)
                Spacer()
                Text("WEEK OF \(keepsakeDate(content.date, "MMM d").uppercased())")
                    .font(.custom("Futura-CondensedExtraBold", size: 16))
                    .foregroundStyle(KeepsakeInk.gold)
            }
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            .background(KeepsakeInk.tangerine)

            Text(keepsakeDate(content.date, "EEEE").uppercased() + " EVENING")
                .font(.custom("Futura-CondensedExtraBold", size: 22))
                .foregroundStyle(KeepsakeInk.ink)
                .padding(.top, 14)
            Rectangle().fill(KeepsakeInk.ink).frame(height: 2).padding(.top, 4)

            ForEach(Self.before, id: \.0) { listing($0) }

            highlight
                .padding(.vertical, 10)

            ForEach(Self.after, id: \.0) { listing($0) }

            Spacer(minLength: 0)
            Text(signature)
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(KeepsakeInk.soft)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(22)
        .frame(width: 600, height: 900)
        .background(KeepsakeInk.newsprint)
    }

    private func listing(_ row: (String, String, String, String)) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(row.0)
                .font(.custom("Futura-CondensedExtraBold", size: 17))
                .frame(width: 46, alignment: .leading)
            Text(row.1)
                .font(.custom("Futura-CondensedExtraBold", size: 13))
                .foregroundStyle(.white)
                .frame(width: 22, height: 22)
                .background(Circle().fill(KeepsakeInk.ink))
            (Text(row.2 + " ").font(.custom("Futura-CondensedExtraBold", size: 15))
             + Text(row.3).font(.custom("Georgia", size: 14)))
                .lineLimit(3)
        }
        .foregroundStyle(KeepsakeInk.ink)
        .padding(.vertical, 8)
        .overlay(Rectangle().fill(KeepsakeInk.ink.opacity(0.25)).frame(height: 1), alignment: .bottom)
    }

    private var highlight: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 10) {
                Text("8:00")
                    .font(.custom("Futura-CondensedExtraBold", size: 24))
                Text("7")
                    .font(.custom("Futura-CondensedExtraBold", size: 16))
                    .foregroundStyle(.white)
                    .frame(width: 28, height: 28)
                    .background(Circle().fill(KeepsakeInk.tangerine))
                Text("FAMILY ROAD SHOW")
                    .font(.custom("Futura-CondensedExtraBold", size: 22))
                Spacer()
                Text("SPECIAL")
                    .font(.custom("Futura-CondensedExtraBold", size: 13))
                    .tracking(1.5)
                    .foregroundStyle(KeepsakeInk.ink)
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(KeepsakeInk.gold)
            }
            HStack(alignment: .top, spacing: 14) {
                KeepsakePicture(image: content.picture)
                    .frame(width: 230, height: 230)
                    .clipped()
                    .saturation(0.85)
                    .overlay(Rectangle().stroke(KeepsakeInk.ink, lineWidth: 1.5))
                VStack(alignment: .leading, spacing: 6) {
                    Text("\"\(content.title)\"")
                        .font(.custom("Georgia-Bold", size: 20))
                        .lineLimit(3).minimumScaleFactor(0.6)
                    Text(keepsakeWords(content, limit: 420))
                        .font(.custom("Georgia", size: 14.5))
                        .lineSpacing(1.5)
                        .minimumScaleFactor(0.6)
                        .frame(maxHeight: .infinity, alignment: .topLeading)
                    if !content.starring.isEmpty {
                        Text("Starring \(content.starringLine). (Color) 60 min.")
                            .font(.custom("Georgia-Italic", size: 13))
                            .lineLimit(2).minimumScaleFactor(0.6)
                    }
                }
            }
            .frame(height: 300)
        }
        .foregroundStyle(KeepsakeInk.ink)
        .padding(14)
        .background(Color.white)
        .overlay(Rectangle().stroke(KeepsakeInk.ink, lineWidth: 3))
    }
}

// MARK: - Travel journal

/// A diary page: ruled lines and a red margin, the date and trip at the top, the cover art taped in as an instant photo,
/// and the retold diary entry in handwriting.
struct TravelJournalKeepsakeView: View {
    let content: KeepsakeContent

    private static let lineGap: CGFloat = 30

    var body: some View {
        ZStack(alignment: .topLeading) {
            KeepsakeInk.paper
            VStack(spacing: Self.lineGap - 1) {
                ForEach(0..<30, id: \.self) { _ in
                    Rectangle().fill(KeepsakeInk.teal.opacity(0.25)).frame(height: 1)
                }
            }
            .padding(.top, 110)
            Rectangle().fill(KeepsakeInk.tangerine.opacity(0.5)).frame(width: 1.5).padding(.leading, 64)

            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline) {
                    Text(keepsakeDate(content.date, "MMMM d, yyyy"))
                        .font(.custom("BradleyHandITCTT-Bold", size: 26))
                        .foregroundStyle(KeepsakeInk.ink)
                    Spacer()
                    if let trip = content.tripName {
                        Text(trip)
                            .font(.custom("BradleyHandITCTT-Bold", size: 22))
                            .foregroundStyle(KeepsakeInk.tangerine)
                            .lineLimit(1).minimumScaleFactor(0.6)
                    }
                }
                .padding(.top, 50)

                HStack(alignment: .top, spacing: 18) {
                    photo
                        .rotationEffect(.degrees(-4))
                        .padding(.top, 18)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(content.title)
                            .font(.custom("BradleyHandITCTT-Bold", size: 26))
                            .foregroundStyle(KeepsakeInk.teal)
                            .lineLimit(3).minimumScaleFactor(0.6)
                        if !content.starring.isEmpty {
                            Text("with \(content.starringLine)")
                                .font(.custom("BradleyHandITCTT-Bold", size: 18))
                                .foregroundStyle(KeepsakeInk.soft)
                                .lineLimit(2).minimumScaleFactor(0.6)
                        }
                    }
                    .padding(.top, 30)
                }

                Text(keepsakeWords(content, limit: 700))
                    .font(.custom("BradleyHandITCTT-Bold", size: 20))
                    .foregroundStyle(KeepsakeInk.ink)
                    .lineSpacing(Self.lineGap - 22)
                    .minimumScaleFactor(0.6)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .padding(.top, 22)

                Text(signature)
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(KeepsakeInk.soft)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.bottom, 16)
            }
            .padding(.leading, 80)
            .padding(.trailing, 28)
        }
        .frame(width: 600, height: 900)
    }

    /// The cover art as an instant photo with two strips of tape.
    private var photo: some View {
        KeepsakePicture(image: content.picture)
            .frame(width: 230, height: 230)
            .clipped()
            .padding(.horizontal, 12)
            .padding(.top, 12)
            .padding(.bottom, 40)
            .background(Color.white)
            .shadow(color: .black.opacity(0.25), radius: 4, x: 1, y: 3)
            .overlay(alignment: .top) {
                HStack {
                    tape.rotationEffect(.degrees(-30))
                    Spacer()
                    tape.rotationEffect(.degrees(30))
                }
                .padding(.horizontal, -10)
                .offset(y: -6)
            }
    }

    private var tape: some View {
        Rectangle().fill(KeepsakeInk.gold.opacity(0.55)).frame(width: 70, height: 22)
    }
}
