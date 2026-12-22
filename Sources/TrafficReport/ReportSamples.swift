import Foundation

/// Sample reports for previews, tests and the skill's format reference.
public enum ReportSamples {
    /// A complete weekly traffic report: narrative, KPIs with a sparkline, a
    /// two-week trend, tabs over the sources and the top pages, a folded
    /// method note, and an alert the reader can toggle with a switch.
    public static let weekly: String = """
    {
      "root": "main",
      "state": { "showAlert": true, "view": "Top sources" },
      "elements": {
        "main": { "type": "Column", "gap": "lg", "children": ["title", "summary", "kpis", "alert-switch", "alert", "trend-card", "explore", "method"] },
        "title": { "type": "Heading", "props": { "text": "Weekly traffic — example.com", "level": "h1" } },
        "summary": { "type": "Text", "props": { "text": "Visits fell **12%** week over week. The drop is concentrated in search traffic to the pricing page; direct and referral traffic are flat.", "variant": "lead", "markdown": true } },
        "kpis": { "type": "Row", "gap": "md", "children": ["kpi-visits", "kpi-visitors", "kpi-bounce"] },
        "kpi-visits": { "type": "Metric", "props": { "label": "Visits", "value": "12,410", "trend": "down", "detail": "−12% vs. last week", "icon": "eye", "sparkline": [
            { "x": "Mon", "y": 1840 }, { "x": "Tue", "y": 1910 }, { "x": "Wed", "y": 1760 }, { "x": "Thu", "y": 1690 }, { "x": "Fri", "y": 1520 }, { "x": "Sat", "y": 1180 }, { "x": "Sun", "y": 1310 }
          ] } },
        "kpi-visitors": { "type": "Metric", "props": { "label": "Unique visitors", "value": "8,930", "trend": "down", "detail": "−8% vs. last week", "icon": "person.2" } },
        "kpi-bounce": { "type": "Metric", "props": { "label": "Bounce rate", "value": "54%", "trend": "up", "sentiment": "bad", "detail": "+6 pts vs. last week", "icon": "arrow.uturn.left", "tint": "orange" } },
        "alert-switch": { "type": "Switch", "props": { "label": "Show the finding", "checked": { "$bindState": "/showAlert" } } },
        "alert": { "type": "Alert", "visible": { "$state": "/showAlert" }, "props": { "type": "warning", "title": "Pricing page bounce rate jumped to 68%", "message": "It was 41% the week before. Check the hero copy that shipped on Tuesday." } },
        "trend-card": { "type": "Card", "props": { "title": "Daily visits", "description": "Last 7 days" }, "children": ["trend"] },
        "trend": { "type": "LineChart", "props": { "height": 200, "series": [
          { "name": "This week", "data": [
            { "x": "Mon", "y": 1840 }, { "x": "Tue", "y": 1910 }, { "x": "Wed", "y": 1760 },
            { "x": "Thu", "y": 1690 }, { "x": "Fri", "y": 1520 }, { "x": "Sat", "y": 1180 },
            { "x": "Sun", "y": 1310 }
          ] },
          { "name": "Last week", "tint": "gray", "data": [
            { "x": "Mon", "y": 2090 }, { "x": "Tue", "y": 2150 }, { "x": "Wed", "y": 2040 },
            { "x": "Thu", "y": 1980 }, { "x": "Fri", "y": 1810 }, { "x": "Sat", "y": 1420 },
            { "x": "Sun", "y": 1540 }
          ] }
        ] } },
        "explore": { "type": "Tabs", "props": { "tabs": ["Top sources", "Top pages"], "value": { "$bindState": "/view" } }, "children": ["sources", "pages"] },
        "sources": { "type": "Card", "props": { "title": "Top sources" }, "children": ["sources-chart", "sources-list"] },
        "sources-chart": { "type": "BarChart", "props": { "data": [
          { "x": "Search", "y": 5820 }, { "x": "Direct", "y": 3110 }, { "x": "Referral", "y": 2040 },
          { "x": "Social", "y": 980 }, { "x": "Email", "y": 460 }
        ], "height": 170 } },
        "sources-list": { "type": "List", "children": ["source-1", "source-2", "source-3"] },
        "source-1": { "type": "ListItem", "props": { "title": "google.com", "subtitle": "Search", "trailing": "5,820", "icon": "magnifyingglass" } },
        "source-2": { "type": "ListItem", "props": { "title": "newsletter", "subtitle": "Email", "trailing": "460", "icon": "envelope", "badge": { "text": "New", "variant": "success" } } },
        "source-3": { "type": "ListItem", "props": { "title": "news.ycombinator.com", "subtitle": "Referral", "trailing": "1,210", "icon": "link" } },
        "pages": { "type": "Card", "props": { "title": "Top pages", "description": "Visits, share of total and change vs. last week" }, "children": ["pages-table"] },
        "pages-table": { "type": "Table", "props": { "columns": [
          { "key": "page", "title": "Page", "width": 1.6 },
          { "key": "visits", "title": "Visits" },
          { "key": "share", "title": "Share", "format": "percent", "decimals": 1 },
          { "key": "change", "title": "Change" }
        ], "rows": [
          { "page": "/", "visits": 6120, "share": 28.1, "change": "−4%" },
          { "page": "/pricing", "visits": 2310, "share": 10.6, "change": "−31%" },
          { "page": "/docs", "visits": 1480, "share": 6.8, "change": "+2%" },
          { "page": "/blog/launch", "visits": 920, "share": 4.2, "change": "new" }
        ] } },
        "method": { "type": "Collapsible", "props": { "title": "Method and data sources", "description": "How the numbers were computed" }, "children": ["method-text"] },
        "method-text": { "type": "Text", "props": { "text": "- Visits and visitors come from the warehouse events table, deduplicated per session.\\n- The share is of all page views in the period; change compares with the week before.\\n- Bounce rate follows the analytics tool's definition: a session with one page view.", "variant": "caption", "markdown": true } }
      }
    }
    """

    /// The element keys of `weekly` in reading order, parents first, for the
    /// stream version.
    static let weeklyElementOrder = [
        "main", "title", "summary", "kpis", "kpi-visits", "kpi-visitors", "kpi-bounce",
        "alert-switch", "alert", "trend-card", "trend", "explore", "sources", "sources-chart",
        "sources-list", "source-1", "source-2", "source-3", "pages", "pages-table",
        "method", "method-text",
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

