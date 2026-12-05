import Foundation

/// Requests for the status items on the other side of the Mac's application menus.
public struct MenuBarExtraRequest: Codable, Sendable {
    public enum Action: Codable, Sendable {
        case list
        case menu(UUID)
        case press(UUID)
        case openOnDesktop(UUID)
        case returnToSource
    }

    public let token: UUID
    public let action: Action

    public init(token: UUID = UUID(), action: Action) {
        self.token = token
        self.action = action
    }
}

public struct MenuBarExtraReply: Codable, Sendable {
    public enum Content: Codable, Sendable {
        case extras([MenuBarExtra])
        case menu([MenuBarExtraCommand])
        case desktopRequired
        case desktopOpened(canReturn: Bool, opened: Bool)
        case done
        case unavailable(String)
    }

    public let token: UUID
    public let content: Content

    public init(token: UUID, content: Content) {
        self.token = token
        self.content = content
    }
}

/// IDs are issued by the host to one connection and refer to one Accessibility snapshot.
public struct MenuBarExtra: Codable, Identifiable, Sendable {
    public let id: UUID
    public let name: String
    public let bundleID: String?

    public init(id: UUID, name: String, bundleID: String?) {
        self.id = id
        self.name = name
        self.bundleID = bundleID
    }
}

public struct MenuBarExtraCommand: Codable, Identifiable, Sendable {
    public let id: UUID
    public let title: String
    public let enabled: Bool
    public let submenu: Bool
    public let mark: String?

    public init(id: UUID, title: String, enabled: Bool, submenu: Bool, mark: String?) {
        self.id = id
        self.title = title
        self.enabled = enabled
        self.submenu = submenu
        self.mark = mark
    }
}
