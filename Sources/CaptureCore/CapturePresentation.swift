import Foundation

public final class CapturePresentation {
    private let model: CaptureModel
    private let display: () -> Void

    public init(model: CaptureModel, display: @escaping () -> Void) {
        self.model = model
        self.display = display
    }

    public func show() {
        if !model.isError { model.message = "" }
        display()
    }
}
