import Foundation

/// US Mac keyboard laid out as a piano on the on-screen keys (C3–C5).
///
/// ```
///    2 3   5 6 7        black
///   Q W E R T Y U I     white (I is the top C)
///
///    S D   G H J        black
///   Z X C V B N M       white
/// ```
enum BananaJamComputerKeyboard {
    /// Chromatic note index from bottom C, or nil when the key is not part of the keyboard.
    static func noteIndex(forKeyCode keyCode: UInt16) -> Int? {
        notesByKeyCode[keyCode]
    }

    /// ANSI virtual key codes → chromatic index.
    private static let notesByKeyCode: [UInt16: Int] = [
        // Lower octave whites: Z X C V B N M
        6: 0, 7: 2, 8: 4, 9: 5, 11: 7, 45: 9, 46: 11,
        // Lower octave blacks: S D G H J
        1: 1, 2: 3, 5: 6, 4: 8, 38: 10,
        // Upper octave whites: Q W E R T Y U I
        12: 12, 13: 14, 14: 16, 15: 17, 17: 19, 16: 21, 32: 23, 34: 24,
        // Upper octave blacks: 2 3 5 6 7
        19: 13, 20: 15, 23: 18, 22: 20, 26: 22,
    ]
}
