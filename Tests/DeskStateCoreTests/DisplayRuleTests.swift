import CoreGraphics
@testable import DeskStateCore
import Testing

private let builtIn = DisplayInfo(uuid: "BUILTIN", name: "Built-in", frame: .zero, visibleFrame: .zero, isMain: true, isBuiltIn: true)
private let studio = DisplayInfo(uuid: "STUDIO", name: "Studio Display", frame: .zero, visibleFrame: .zero, isMain: false, isBuiltIn: false)
private let dell = DisplayInfo(uuid: "DELL", name: "DELL U2723QE", frame: .zero, visibleFrame: .zero, isMain: false, isBuiltIn: false)

@Suite struct DisplayRuleTests {
    @Test func currentRuleRecordsMonitorsAndLid() {
        let lidOpen = DisplayRule.current([builtIn, studio, dell], isLaptop: true)
        #expect(lidOpen.monitors.map(\.uuid) == ["STUDIO", "DELL"])
        #expect(lidOpen.lid == .open)
        #expect(lidOpen.summary == "Studio Display + DELL U2723QE · MacBook open")

        // Lid closed: the built-in screen isn't listed at all.
        #expect(DisplayRule.current([studio], isLaptop: true).lid == .closed)
        // Desktop Macs have no lid.
        #expect(DisplayRule.current([studio], isLaptop: false).lid == nil)
    }

    @Test func needsEveryMonitorAndIgnoresOthers() {
        let rule = DisplayRule(monitors: [.init(uuid: "STUDIO", name: "Studio Display")], lid: .either)
        #expect(rule.matches([builtIn, studio]))
        #expect(rule.matches([builtIn, studio, dell]))
        #expect(!rule.matches([builtIn, dell]))
        #expect(!rule.matches([builtIn]))
    }

    @Test func lidState() {
        let monitors = [DisplayRule.Monitor(uuid: "STUDIO", name: "Studio Display")]
        #expect(DisplayRule(monitors: monitors, lid: .open).matches([builtIn, studio]))
        #expect(!DisplayRule(monitors: monitors, lid: .open).matches([studio]))
        #expect(DisplayRule(monitors: monitors, lid: .closed).matches([studio]))
        #expect(!DisplayRule(monitors: monitors, lid: .closed).matches([builtIn, studio]))
        #expect(DisplayRule(monitors: monitors, lid: .either).matches([studio]))
        #expect(DisplayRule(monitors: monitors, lid: nil).matches([studio]))
    }

    @Test func emptyRuleNeverMatches() {
        #expect(!DisplayRule(monitors: [], lid: .either).matches([builtIn, studio]))
    }

    @Test func moreSpecificRulesRankHigher() {
        let one = DisplayRule(monitors: [.init(uuid: "STUDIO", name: "")], lid: .either)
        let oneWithLid = DisplayRule(monitors: [.init(uuid: "STUDIO", name: "")], lid: .open)
        let two = DisplayRule(monitors: [.init(uuid: "STUDIO", name: ""), .init(uuid: "DELL", name: "")], lid: .either)
        #expect(oneWithLid.specificity > one.specificity)
        #expect(two.specificity > oneWithLid.specificity)
    }

    @Test func keyIgnoresMonitorOrder() {
        let a = DisplayRule(monitors: [.init(uuid: "STUDIO", name: ""), .init(uuid: "DELL", name: "")], lid: .open)
        let b = DisplayRule(monitors: [.init(uuid: "DELL", name: ""), .init(uuid: "STUDIO", name: "")], lid: .open)
        #expect(a.key == b.key)
        #expect(a.key != DisplayRule(monitors: a.monitors, lid: .closed).key)
    }

    @Test func workspacesWithoutARuleMatchTheirSavedDisplaysExactly() {
        let legacy = Workspace(name: "Old", displays: [builtIn, studio], apps: [], restoreOnDisplayChange: true)
        #expect(legacy.displayMatch([builtIn, studio]) != nil)
        #expect(legacy.displayMatch([studio]) == nil)
        #expect(legacy.displayMatch([builtIn, studio, dell]) == nil)
    }
}
