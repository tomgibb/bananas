import Foundation

/// A control-strip / launcher entry for another plugin's primary menu action.
public struct PluginLaunch {
    public let id: String
    public let title: String
    public let summary: String
    public let action: () -> Void

    public init(
        id: String,
        title: String,
        summary: String = "",
        action: @escaping () -> Void
    ) {
        self.id = id
        self.title = title
        self.summary = summary
        self.action = action
    }
}
