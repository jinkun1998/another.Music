import Foundation

public struct AnotherAppDescriptor: Codable, Sendable, Identifiable {
    public let id: String
    public let name: String
    public let subtitle: String
    public let symbolName: String
    public let accentHex: String
    public let downloadURL: String

    public init(
        id: String,
        name: String,
        subtitle: String,
        symbolName: String,
        accentHex: String,
        downloadURL: String
    ) {
        self.id = id
        self.name = name
        self.subtitle = subtitle
        self.symbolName = symbolName
        self.accentHex = accentHex
        self.downloadURL = downloadURL
    }
}

public enum AppMetadata {
    public static let compatibility = "Compatible with Mochy Music & YouTube InnerTube"
    public static let mochyCredit = "Built on top of Mochy Music by realidkroo."
    public static let mochyURL = "https://github.com/realidkroo/mochy-music"
    public static let sponsorURL = "https://github.com/sponsors/jinkun1998"
    public static let releasesURL = "https://github.com/jinkun1998/another.Music/releases/latest"

    public static let anotherApps: [AnotherAppDescriptor] = [
        AnotherAppDescriptor(
            id: "another.notch",
            name: "another.Notch",
            subtitle: "Dynamic Island & productivity hub for macOS",
            symbolName: "macbook.gen2",
            accentHex: "#4C8DFF",
            downloadURL: "https://github.com/jinkun1998/another.notch/releases/latest"
        ),
        AnotherAppDescriptor(
            id: "another.music",
            name: AppIdentity.displayName,
            subtitle: AppIdentity.tagline,
            symbolName: "music.note.house.fill",
            accentHex: "#FF4D6D",
            downloadURL: "https://github.com/jinkun1998/another.Music/releases/latest"
        ),
        AnotherAppDescriptor(
            id: "another.messenger",
            name: "another.Messenger",
            subtitle: "Native desktop Messenger client for macOS",
            symbolName: "message.fill",
            accentHex: "#6366F1",
            downloadURL: "https://github.com/jinkun1998/another.Messenger/releases/latest"
        ),
        AnotherAppDescriptor(
            id: "another.mqtt",
            name: "another.MQTT",
            subtitle: "Modern, lightweight MQTT desktop client",
            symbolName: "antenna.radiowaves.left.and.right",
            accentHex: "#14B8A6",
            downloadURL: "https://github.com/jinkun1998/another.MQTT/releases/latest"
        )
    ]
}
