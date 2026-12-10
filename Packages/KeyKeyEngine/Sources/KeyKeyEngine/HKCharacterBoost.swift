import Foundation

/// Everyday Hong Kong Cantonese characters that the Mandarin language model ranks very low or
/// not at all (嘅 咗 啲 哋 嚟 喺 are absent from it entirely).
///
/// Cangjie and Simplex sort the characters that share a code by that model's single-character
/// ranking, and rank a character it has never seen behind every one it has — so 嘅 would sit
/// behind rare characters with the same code. Lifting these characters to a common-word score
/// puts them where a Hong Kong typist expects them. It only reorders candidates that share a
/// code; it adds no candidate and removes none, and the user's own selection counts still come
/// first (see `CandidateOrdering`).
///
/// The score sits at the level of common Mandarin function words (呢 −3.5, 係 −3.6) and never
/// lowers a character the model already ranks higher.
public enum HKCharacterBoost {
    /// Score the characters are lifted to. Same scale as `LanguageModel.characterScores`:
    /// higher = more common.
    public static let score = -3.5

    /// 嘅 咗 啲 哋 嚟 喺 唔 冇 諗 佢 咁 嘢 啱 俾 嗰 咩 揾 攞 瞓 搵
    public static let characters: [Character] = Array("嘅咗啲哋嚟喺唔冇諗佢咁嘢啱俾嗰咩揾攞瞓搵")

    /// `rank` with every character in ``characters`` raised to at least ``score``.
    public static func applying(to rank: [Character: Double],
                                score: Double = HKCharacterBoost.score) -> [Character: Double] {
        var boosted = rank
        for character in characters {
            if let existing = boosted[character], existing >= score { continue }
            boosted[character] = score
        }
        return boosted
    }
}
