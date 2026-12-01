import Foundation

/// Writing with a helper's guesses (speculative decoding; docs/models.md, NVIDIA's DFlash
/// helper): the model reads the token it last chose and the helper's guesses after it in one
/// pass, then chooses its own token at each place in turn, exactly as it would have one at a
/// time. Its choices are kept while they agree with the guesses; the first that doesn't is its
/// own next token. So it writes what it would have written without the helper, in fewer passes.
public enum Speculation {
    /// The model's choices over a pass that read `guesses` after its last token: `choose(row)` is
    /// its token at `row` of the pass (row 0 follows its last token, row i follows guess i - 1).
    /// It goes on while a choice is the guess at its row and doesn't end the turn (`ends`), and
    /// stops after the first that differs or ends, or after the row past the last guess.
    public static func verify<Token: Equatable>(_ guesses: [Token], choose: (Int) -> Token, ends: (Token) -> Bool) -> [Token] {
        var chosen: [Token] = []
        for row in 0...guesses.count {
            let token = choose(row)
            chosen.append(token)
            if ends(token) || row == guesses.count || token != guesses[row] { break }
        }
        return chosen
    }

    /// What of a pass is kept, from the model's `chosen` tokens (`verify`): the guesses it agreed
    /// with, already read in the pass and kept in its cache after the token it read first, and
    /// its next token, which isn't read yet. `limit`: the most tokens it may still write.
    public struct Kept<Token: Equatable>: Equatable {
        /// The tokens it wrote in this pass, in order, short of a turn's end.
        public var written: [Token]
        /// How many of them are read in the cache already (guesses it agreed with).
        public var read: Int
        /// It ended its turn.
        public var ended: Bool

        public init(_ chosen: [Token], limit: Int, ends: (Token) -> Bool) {
            var written = Array(chosen.prefix { !ends($0) })
            ended = written.count < chosen.count && written.count < max(limit, 0)
            written = Array(written.prefix(max(limit, 0)))
            self.written = written
            // Every choice but the pass's last was a guess it agreed with, read in the pass.
            read = min(written.count, max(chosen.count - 1, 0))
        }
    }
}

/// How the helper's guesses fared, for the log: passes, guesses made, guesses kept.
public struct GuessTally: Sendable, Equatable {
    public private(set) var passes = 0
    public private(set) var guessed = 0
    public private(set) var kept = 0

    public init() {}

    public mutating func add(guessed: Int, kept: Int) {
        passes += 1
        self.guessed += guessed
        self.kept += kept
    }

    /// The tokens each pass of the model wrote, on average: one of its own and the guesses kept.
    public var perPass: Double { passes == 0 ? 0 : Double(passes + kept) / Double(passes) }
}
