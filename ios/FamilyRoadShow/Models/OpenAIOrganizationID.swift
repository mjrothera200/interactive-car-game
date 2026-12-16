import Foundation

/// Matt's OpenAI organization id, sent as the `OpenAI-Organization` HTTP
/// header on every OpenAI request (see `OpenAIClient.authorizedRequest`)
/// so usage and billing land against this specific org rather than
/// whichever org the API key's owning account defaults to — useful once
/// an API key belongs to more than one org. Unlike the API key
/// (`OpenAIAPIKeyProvider`), an organization id isn't a secret — OpenAI's
/// own docs note it's safe to include in client-side requests — so this
/// is a plain constant rather than an obfuscated one.
enum OpenAIOrganizationID {
    static let value = "org-oLQBNcy1XWYMuSqEa6FS4yRb"
}
