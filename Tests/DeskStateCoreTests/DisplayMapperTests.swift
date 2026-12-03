import CoreGraphics
@testable import DeskStateCore
import Testing

private let laptop = DisplayInfo(
    uuid: "LAPTOP", name: "Built-in",
    frame: CGRect(x: 0, y: 0, width: 1512, height: 982),
    visibleFrame: CGRect(x: 0, y: 33, width: 1512, height: 949),
    isMain: true
)

private let external = DisplayInfo(
    uuid: "EXTERNAL", name: "Studio Display",
    frame: CGRect(x: 1512, y: -500, width: 2560, height: 1440),
    visibleFrame: CGRect(x: 1512, y: -475, width: 2560, height: 1415),
    isMain: false
)

private let otherExternal = DisplayInfo(
    uuid: "OTHER", name: "Office Monitor",
    frame: CGRect(x: 1512, y: 0, width: 1920, height: 1080),
    visibleFrame: CGRect(x: 1512, y: 25, width: 1920, height: 1055),
    isMain: false
)

@Suite struct DisplayMapperTests {
    @Test func sameDisplaysKeepFramesUnchanged() {
        let mapper = DisplayMapper(saved: [laptop, external], current: [laptop, external])
        let frame = CGRect(x: 1600, y: -400, width: 1200, height: 900)
        #expect(mapper.map(frame, from: "EXTERNAL") == frame)
    }

    @Test func windowFromMissingDisplayLandsOnMainDisplay() {
        let mapper = DisplayMapper(saved: [laptop, external], current: [laptop])
        let mapped = mapper.map(CGRect(x: 1512, y: -475, width: 1280, height: 1415), from: "EXTERNAL")
        // Left half of the external display becomes the left half of the laptop.
        #expect(mapped == CGRect(x: 0, y: 33, width: 756, height: 949))
        #expect(laptop.visibleFrame.contains(mapped))
    }

    @Test func replacementMonitorTakesTheMissingOnesWindows() {
        let mapper = DisplayMapper(saved: [laptop, external], current: [laptop, otherExternal])
        #expect(mapper.targetDisplay(forSaved: "EXTERNAL")?.uuid == "OTHER")
        let mapped = mapper.map(external.visibleFrame, from: "EXTERNAL")
        #expect(mapped == otherExternal.visibleFrame)
    }

    @Test func movedDisplayTranslatesWindows() {
        var rearranged = external
        rearranged.frame.origin = CGPoint(x: -2560, y: 0)
        rearranged.visibleFrame.origin = CGPoint(x: -2560, y: 25)
        let mapper = DisplayMapper(saved: [laptop, external], current: [laptop, rearranged])
        let mapped = mapper.map(CGRect(x: 1612, y: -375, width: 800, height: 600), from: "EXTERNAL")
        #expect(mapped == CGRect(x: -2460, y: 125, width: 800, height: 600))
    }

    @Test func unknownDisplayFallsBackToFrameLocation() {
        let mapper = DisplayMapper(saved: [laptop], current: [laptop])
        let frame = CGRect(x: 100, y: 100, width: 500, height: 400)
        #expect(mapper.map(frame, from: nil) == frame)
    }

    @Test func clampKeepsWindowsInsideBounds() {
        let bounds = CGRect(x: 0, y: 25, width: 1000, height: 800)
        #expect(DisplayMapper.clamp(CGRect(x: 900, y: 0, width: 300, height: 200), to: bounds)
            == CGRect(x: 700, y: 25, width: 300, height: 200))
        #expect(DisplayMapper.clamp(CGRect(x: -50, y: 50, width: 2000, height: 2000), to: bounds) == bounds)
    }

    @Test func bestMatchPicksLargestOverlapThenNearest() {
        let straddling = CGRect(x: 1400, y: 100, width: 600, height: 400)
        #expect(DisplayInfo.bestMatch(for: straddling, in: [laptop, external])?.uuid == "EXTERNAL")
        let offscreen = CGRect(x: -900, y: 100, width: 200, height: 200)
        #expect(DisplayInfo.bestMatch(for: offscreen, in: [laptop, external])?.uuid == "LAPTOP")
    }

    @Test func fingerprintIgnoresOrder() {
        #expect(DisplayInfo.fingerprint([laptop, external]) == DisplayInfo.fingerprint([external, laptop]))
        #expect(DisplayInfo.fingerprint([laptop]) != DisplayInfo.fingerprint([laptop, external]))
    }
}
