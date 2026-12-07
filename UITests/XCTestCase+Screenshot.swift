import XCTest

extension XCTestCase {
    /// Keeps a named app screenshot in the result bundle even when the test passes.
    @MainActor
    func captureScreenshot(_ name: String, of app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "ui-screenshot-\(name)"
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
