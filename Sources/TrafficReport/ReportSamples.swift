import Foundation

/// Sample reports for previews, tests and the skill's format reference.
public enum ReportSamples {
    /// A complete weekly traffic report: narrative, KPIs, a trend, sources,
    /// and an alert the reader can toggle with a switch.
    public static let weekly: String = """
    {
      "root": "main",
      "state": { "showAlert": true },
      "elements": {
        "main": { "type": "Column", "gap": "lg", "children": ["title", "summary", "kpis", "alert-switch", "alert", "trend-card", "sources"] },
        "title": { "type": "Heading", "props": { "text": "Weekly traffic — example.com", "level": "h1" } },
        "summary": { "type": "Text", "props": { "text": "Visits fell 12% week over week. The drop is concentrated in search traffic to the pricing page; direct and referral traffic are flat.", "variant": "lead" } },
        "kpis": { "type": "Row", "gap": "md", "children": ["kpi-visits", "kpi-visitors", "kpi-bounce"] },
        "kpi-visits": { "type": "Metric", "props": { "label": "Visits", "value": "12,410", "trend": "down", "detail": "−12% vs. last week", "icon": "eye" } },
        "kpi-visitors": { "type": "Metric", "props": { "label": "Unique visitors", "value": "8,930", "trend": "down", "detail": "−8% vs. last week", "icon": "person.2" } },
        "kpi-bounce": { "type": "Metric", "props": { "label": "Bounce rate", "value": "54%", "trend": "up", "detail": "+6 pts vs. last week", "icon": "arrow.uturn.left", "tint": "orange" } },
        "alert-switch": { "type": "Switch", "props": { "label": "Show the finding", "checked": { "$bindState": "/showAlert" } } },
        "alert": { "type": "Alert", "visible": { "$state": "/showAlert" }, "props": { "type": "warning", "title": "Pricing page bounce rate jumped to 68%", "message": "It was 41% the week before. Check the hero copy that shipped on Tuesday." } },
        "trend-card": { "type": "Card", "props": { "title": "Daily visits", "description": "Last 7 days" }, "children": ["trend"] },
        "trend": { "type": "LineChart", "props": { "data": [
          { "x": "Mon", "y": 1840 }, { "x": "Tue", "y": 1910 }, { "x": "Wed", "y": 1760 },
          { "x": "Thu", "y": 1690 }, { "x": "Fri", "y": 1520 }, { "x": "Sat", "y": 1180 },
          { "x": "Sun", "y": 1310 }
        ], "height": 200 } },
        "sources": { "type": "Card", "props": { "title": "Top sources" }, "children": ["sources-chart", "sources-list"] },
        "sources-chart": { "type": "BarChart", "props": { "data": [
          { "x": "Search", "y": 5820 }, { "x": "Direct", "y": 3110 }, { "x": "Referral", "y": 2040 },
          { "x": "Social", "y": 980 }, { "x": "Email", "y": 460 }
        ], "height": 170 } },
        "sources-list": { "type": "List", "children": ["source-1", "source-2", "source-3"] },
        "source-1": { "type": "ListItem", "props": { "title": "google.com", "subtitle": "Search", "trailing": "5,820", "icon": "magnifyingglass" } },
        "source-2": { "type": "ListItem", "props": { "title": "newsletter", "subtitle": "Email", "trailing": "460", "icon": "envelope" } },
        "source-3": { "type": "ListItem", "props": { "title": "news.ycombinator.com", "subtitle": "Referral", "trailing": "1,210", "icon": "link" } }
      }
    }
    """

    /// The element keys of `weekly` in reading order, parents first, for the
    /// stream version.
    static let weeklyElementOrder = [
        "main", "title", "summary", "kpis", "kpi-visits", "kpi-visitors", "kpi-bounce",
        "alert-switch", "alert", "trend-card", "trend", "sources", "sources-chart",
        "sources-list", "source-1", "source-2", "source-3",
    ]

    /// The same report as a JSONL patch stream: one RFC 6902 `add` per line,
    /// parents before children, the way a model emits it.
    public static let weeklyStream: String = {
        guard let spec = try? JSONSerialization.jsonObject(with: Data(weekly.utf8)) as? [String: Any],
              let elements = spec["elements"] as? [String: Any] else { return "" }
        var lines: [String] = []
        func add(_ path: String, _ value: Any) {
            let patch: [String: Any] = ["op": "add", "path": path, "value": value]
            let data = (try? JSONSerialization.data(withJSONObject: patch, options: [.sortedKeys])) ?? Data()
            lines.append(String(decoding: data, as: UTF8.self))
        }
        add("/root", spec["root"] ?? "main")
        for key in weeklyElementOrder {
            if let element = elements[key] { add("/elements/\(key)", element) }
        }
        if let state = spec["state"] as? [String: Any] {
            for key in state.keys.sorted() { add("/state/\(key)", state[key]!) }
        }
        return lines.joined(separator: "\n") + "\n"
    }()

    /// The start of the stream, cut mid-line the way a chunk arrives.
    public static let weeklyStreamPrefix: String = {
        let cut = weeklyStream.index(weeklyStream.startIndex, offsetBy: 420)
        return String(weeklyStream[..<cut])
    }()

    /// A spec with problems: a missing child and an unknown component.
    public static let broken: String = """
    {
      "root": "main",
      "elements": {
        "main": { "type": "Column", "children": ["kpi", "missing"] },
        "kpi": { "type": "Sparkline", "props": { "data": [] } }
      }
    }
    """
}

