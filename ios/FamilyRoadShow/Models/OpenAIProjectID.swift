import Foundation

/// Matt's OpenAI project id, sent as the `OpenAI-Project` HTTP header on
/// every OpenAI request (see `OpenAIClient.authorizedRequest`) so usage
/// and billing land against this specific project within
/// `OpenAIOrganizationID`, rather than whichever project the API key
/// defaults to — useful once an org has more than one project. Like the
/// organization id and unlike the API key (`OpenAIAPIKeyProvider`), a
/// project id isn't a secret — OpenAI's own docs note it's safe to
/// include in client-side requests — so this is a plain constant rather
/// than an obfuscated one.
enum OpenAIProjectID {
    static let value = "proj_XOn7fhKSaTewxg1XefNyuQFD"
}
