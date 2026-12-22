import Foundation
import MSP

public extension AppIdentity {
    static var app: AppIdentity {
        AppIdentity(
            displayName: AppInfo.displayName,
            bundleID: AppInfo.bundleID,
            version: AppInfo.version,
            build: AppInfo.build,
            commandName: AppInfo.commandName,
            skillName: AppInfo.skillName
        )
    }
}

/// The app's own refusal codes, in the JSON-RPC range -32000…-32099.
public enum AgentCode {
    public static let unknownReport = -32002
    public static let ambiguousReport = -32003
    public static let invalidDocument = -32004
    public static let wrongFormat = -32005
}

public extension AgentFailure {
    /// No report matches the request's id or title.
    static let unknownReport = AgentFailure(code: AgentCode.unknownReport, reason: "unknown-report", message: "No report matches")
    /// More than one report carries the requested title.
    static let ambiguousReport = AgentFailure(code: AgentCode.ambiguousReport, reason: "ambiguous-report", message: "Several reports share that title")
    /// The document is neither a spec nor a patch stream, or is not JSON.
    static let invalidDocument = AgentFailure(code: AgentCode.invalidDocument, reason: "invalid-document", message: "The document could not be read as a report")
    /// The operation needs the other format: replacing a stream, or
    /// appending to a complete spec.
    static let wrongFormat = AgentFailure(code: AgentCode.wrongFormat, reason: "wrong-format", message: "The report has the other format")
}

/// The methods trafficreportctl calls. The names are the CLI command names, so
/// the guide a model reads and the wire it drives cannot disagree; `ping` is
/// the one method without a command (`doctor` uses it as the probe).
public enum AgentMethod: String, RPCMethod {
    case ping, snapshot, reports, catalog, push, append, finish, open, remove, show, theme, export, preview
}

/// A method's parameters. Flat, every field optional, so a method reads only
/// what it needs and older peers decode newer requests unchanged.
public struct AgentParams: RPCParams {
    /// Report id or unique title: `append`, `finish`, `open`, `remove`,
    /// `export`, `preview`, and `push` with a target to replace.
    public var report: String?
    /// For `push`: the report title.
    public var title: String?
    /// For `push`: the site the report is about, e.g. `example.com`.
    public var site: String?
    /// For `push` and `append`: the document, or the chunk to append.
    public var text: String?
    /// For `theme`: `system`, `light` or `dark`.
    public var theme: String?
    /// For `preview`: the page width in points, 860 by default.
    public var width: Double?
    /// For `preview`: where to write the PNG; a per-report file in the
    /// app's Previews folder by default.
    public var out: String?
    /// For `preview`: force the dark or light appearance; the system's by
    /// default.
    public var dark: Bool?

    public init() {}

    public init(report: String? = nil, title: String? = nil, site: String? = nil, text: String? = nil, theme: String? = nil, width: Double? = nil, out: String? = nil, dark: Bool? = nil) {
        self.report = report
        self.title = title
        self.site = site
        self.text = text
        self.theme = theme
        self.width = width
        self.out = out
        self.dark = dark
    }
}

public typealias AgentRequest = RPCRequest<AgentMethod, AgentParams>

/// The app's socket server, bound to its request type.
public typealias AgentServer = MSP.AgentSocketServer<AgentRequest>

public extension AgentRequest {
    init(method: AgentMethod, report: String? = nil, title: String? = nil, site: String? = nil, text: String? = nil, theme: String? = nil, width: Double? = nil, out: String? = nil, dark: Bool? = nil) {
        self.init(method: method, params: AgentParams(report: report, title: title, site: site, text: text, theme: theme, width: width, out: out, dark: dark))
    }
}

