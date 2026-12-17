import Foundation

public enum AppIdentity {
    public static let displayName = "anotherMusic"
    public static let familyName = "another.*"
    public static let tagline = "Sleek music player with synced lyrics & AutoMix"
    public static let navigationSections = ["Home", "Search", "Library", "Account"]
}

public enum TransitionMode: String, CaseIterable, Sendable {
    case automix = "Auto Mix"
    case crossfade = "Cross Fade"
    case off = "Off"
}

public enum RepeatMode: String, CaseIterable, Sendable {
    case off = "Off"
    case all = "All"
    case one = "One"
}

public enum SleepTimerOption: String, CaseIterable, Sendable {
    case off = "Off"
    case min15 = "15 min"
    case min30 = "30 min"
    case min45 = "45 min"
    case min60 = "60 min"
    case endOfTrack = "End of track"
}
