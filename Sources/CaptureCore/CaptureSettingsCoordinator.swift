import Combine
import Foundation

public final class CaptureSettingsCoordinator: ObservableObject {
    @Published public private(set) var current: CaptureSettings?
    private let store: CaptureSettingsStore

    public init(store: CaptureSettingsStore, current: CaptureSettings?) {
        self.store = store
        self.current = current
    }

    public func apply(_ settings: CaptureSettings, activate: (CaptureShortcut) throws -> Void) throws {
        let data = try store.prepare(settings)
        try activate(settings.shortcut)
        store.commit(data)
        current = settings
    }
}
