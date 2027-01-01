import CoreGraphics
import Foundation
import Testing
@testable import Core

/// The TV is read from across the room: no text on it is under 23 points,
/// whatever size the screen that drew it was written for.
struct HearthScaleTests {
    @Test func noTVTextTokenIsUnderTheMinimum() {
        #expect(HearthTVType.all.allSatisfy { $0 >= HearthScale.minimumTVText })
        #expect(HearthTVType.body == 29) // tvOS's own body
    }

    @Test(arguments: stride(from: 6.0, through: 60.0, by: 0.5).map { CGFloat($0) })
    func everySizeIsReadableOnTheTVAndUntouchedElsewhere(size: CGFloat) {
        #expect(HearthScale.text(size, onTV: true) >= HearthScale.minimumTVText)
        #expect(HearthScale.text(size, onTV: false) == size)
        #expect(HearthScale.length(size, onTV: false) == size)
    }

    /// A phone's size lands on a step of the TV's own scale, so two screens
    /// can't draw the same thing a point or two apart.
    @Test func phoneSizesLandOnTheTVsScale() {
        for size in stride(from: CGFloat(9), to: HearthScale.minimumTVText, by: 1) {
            #expect(HearthTVType.all.contains(HearthScale.text(size, onTV: true)))
        }
        #expect(HearthScale.text(15, onTV: true) == HearthTVType.body)
        #expect(HearthScale.text(12, onTV: true) == HearthTVType.caption)
        #expect(HearthScale.text(56, onTV: true) == 56)
    }

    @Test func theLogoGrowsOnlyOnTheTV() {
        #expect(HearthLogo.Size.regular.mark(onTV: false) == 28)
        #expect(HearthLogo.Size.launch.mark(onTV: false) == 28)
        #expect(HearthLogo.Size.launch.mark(onTV: true) >= 120)
    }

    /// The TV's own views say no size under the minimum: `Font.hearth…` would
    /// read it as a phone's, and `.system(size:)` would draw it that small
    /// (the guide's times were 18).
    @Test func noTVViewIsWrittenWithAPhoneSize() throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let pattern = #/(?:system\(size: |hearth(?:Text|Display|Mono)\()(\d+(?:\.\d+)?)[,)]/#
        var files = 0
        for folder in ["App/Sources", "Packages"] {
            let walk = try #require(FileManager.default.enumerator(at: root.appendingPathComponent(folder), includingPropertiesForKeys: nil))
            for case let url as URL in walk {
                if [".build", ".swiftpm", "Tests"].contains(url.lastPathComponent) { walk.skipDescendants(); continue }
                guard url.pathExtension == "swift", url.lastPathComponent.contains("TV"),
                      // The whole Live TV tab's entry, not a TV view.
                      !url.lastPathComponent.hasPrefix("LiveTV") else { continue }
                files += 1
                for match in try String(contentsOf: url, encoding: .utf8).matches(of: pattern) {
                    let size = try #require(Double(match.1))
                    #expect(size >= Double(HearthScale.minimumTVText), "\(url.lastPathComponent): \(match.0)")
                }
            }
        }
        #expect(files >= 8)
    }
}

struct TVButtonFlowTests {
    /// A movie part way through: four buttons, none narrower than its words,
    /// none past the edge.
    @Test func buttonsWrapRatherThanShrink() {
        let sizes = [300, 390, 250, 340].map { CGSize(width: $0, height: 66) }
        let frames = TVButtonFlow.frames(for: sizes, width: 1100, spacing: 24)
        #expect(frames.map(\.size) == sizes)
        #expect(frames.allSatisfy { $0.maxX <= 1100 })
        #expect(frames.map(\.minY) == [0, 0, 0, 90])
        #expect(frames[3].minX == 0)
    }

    @Test func oneLineWhenTheyFit() {
        let frames = TVButtonFlow.frames(for: [100, 100].map { CGSize(width: $0, height: 66) }, width: 224, spacing: 24)
        #expect(frames.map(\.minX) == [0, 124])
        #expect(frames.map(\.minY) == [0, 0])
    }
}
