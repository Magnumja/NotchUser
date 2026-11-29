import Foundation

/// Conversation gestures, independent of the persistent appearance preferences.
enum NusyExpression: String, CaseIterable {
    case idle, listening, thinking, answering, happy, confused

    /// Listening lasts only as long as the microphone session owns it. Other gestures settle.
    var hold: TimeInterval? {
        switch self {
        case .idle, .listening: return nil
        case .thinking: return 52   // as long as an answer may take; whoever asked ends it
        case .answering: return 2.2
        case .happy: return 1.4
        case .confused: return 1.8
        }
    }
}
