import Foundation
import MSP
import Testing
@testable import TrafficReport

struct AgentSkillTests {
    @Test("the bundled skill keeps the directory layout harnesses expect")
    func bundledSkillLayout() throws {
        let skill = try #require(AgentSkillLink.skillDirectory(for: .app, in: .module))
        #expect(skill.lastPathComponent == "traffic-report")
        let skillFile = skill.appendingPathComponent("SKILL.md")
        let installFile = skill.appendingPathComponent("references/install.md")
        let formatFile = skill.appendingPathComponent("references/report-format.md")
        let openAIFile = skill.appendingPathComponent("agents/openai.yaml")
        for file in [skillFile, installFile, formatFile, openAIFile] {
            #expect(FileManager.default.fileExists(atPath: file.path), "\(file.lastPathComponent) is missing")
        }

        let text = try String(contentsOf: skillFile, encoding: .utf8)
        #expect(text.contains("name: traffic-report"))
        #expect(text.contains("trafficreportctl skill"))
        #expect(text.contains("[trafficreportctl:skill] end of guide"))
        #expect(text.contains("~/Library/Application Support/TrafficReport/agent.sock"))
        #expect(text.contains("references/report-format.md"))
    }

    @Test("the format reference carries the sample report and the stream form")
    func formatReference() throws {
        let skill = try #require(AgentSkillLink.skillDirectory(for: .app, in: .module))
        let format = try String(contentsOf: skill.appendingPathComponent("references/report-format.md"), encoding: .utf8)
        // The complete example is the sample the app itself renders.
        #expect(format.contains(ReportSamples.weekly))
        #expect(format.contains("\"op\":\"add\",\"path\":\"/root\""))
        #expect(format.contains("$bindState"))
    }

    @Test("the identity, the link path and the socket follow the app name")
    func identityAndPaths() {
        #expect(AgentSkillLink.linkURL(for: .app).path.hasSuffix("/.agents/skills/traffic-report"))
        let socket = AgentSocketPath.defaultURL(for: .app)
        #expect(socket.lastPathComponent == "agent-bare.sock")
        #expect(socket.path.contains(AppInfo.displayName))
        #expect(AgentSocketPath.fitsKernelLimit(socket))
        #expect(AppIdentity.app == AppIdentity(
            displayName: AppInfo.displayName, bundleID: AppInfo.bundleID,
            version: AppInfo.version, build: AppInfo.build,
            commandName: "trafficreportctl", skillName: "traffic-report"
        ))
    }
}

