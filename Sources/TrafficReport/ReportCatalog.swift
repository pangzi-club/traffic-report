import Foundation
import JSONRenderCore

/// The vocabulary reports may use: the native catalog's components with the
/// props their renderers read, declared for validation, for `trafficreportctl
/// catalog` and for the skill guide. `ReportCatalogTests` checks that every
/// component the renderer knows is declared here.
public enum ReportCatalog {
    public static let name = "traffic-report"

    static let gap = "\"none\" | \"xs\" | \"sm\" | \"md\" | \"lg\" | \"xl\" | points"
    static let tint = "blue | green | orange | red | purple | pink | teal | indigo | yellow | brown | gray | mint | cyan"
    static let icon = "SF Symbol name"
    static let data = "array of {x, y} rows (other keys through xKey/yKey)"
    static let series = "array of {name, data: [{x, y}], tint?}: several series over the same x"
    static let format = "number | percent | compact | text; for numeric cells"

    /// The components in the order the vocabulary text lists them: layout,
    /// content, data, then controls.
    public static let components: [CatalogComponent] = [
        CatalogComponent(name: "Card", description: "A grouped surface: a heading, a chart and a caption in one block.", props: [
            CatalogProperty(name: "title", type: "string"),
            CatalogProperty(name: "description", type: "string"),
            CatalogProperty(name: "icon", type: "string", description: icon),
            CatalogProperty(name: "tint", type: "string", description: tint),
        ]),
        CatalogComponent(name: "Stack", description: "Vertical (default) or horizontal stack of children.", props: [
            CatalogProperty(name: "direction", type: "string", description: "\"vertical\" or \"horizontal\""),
            CatalogProperty(name: "gap", type: "string | number", description: gap),
            CatalogProperty(name: "align", type: "string"),
            CatalogProperty(name: "justify", type: "string"),
        ]),
        CatalogComponent(name: "Row", description: "Horizontal stack of children.", props: [
            CatalogProperty(name: "gap", type: "string | number", description: gap),
        ]),
        CatalogComponent(name: "Column", description: "Vertical stack of children.", props: [
            CatalogProperty(name: "gap", type: "string | number", description: gap),
        ]),
        CatalogComponent(name: "Grid", description: "Equal-width columns of children.", props: [
            CatalogProperty(name: "columns", type: "number", description: "1 to 6, default 2"),
            CatalogProperty(name: "gap", type: "string | number", description: gap),
            CatalogProperty(name: "span", type: "object", description: "{childKey: columns} for a child that takes several columns, e.g. {\"chart\": 3}; Metric cells stretch to the row, a Card keeps its own height"),
            CatalogProperty(name: "minWidth", type: "number", description: "The least column width before the grid uses fewer columns; default 140"),
        ]),
        CatalogComponent(name: "Separator", description: "A horizontal divider."),
        CatalogComponent(name: "Heading", description: "A section title.", props: [
            CatalogProperty(name: "text", type: "string", required: true),
            CatalogProperty(name: "level", type: "string", description: "\"h1\" | \"h2\" | \"h3\" | \"h4\", default h2"),
        ]),
        CatalogComponent(name: "Text", description: "A paragraph or a caption.", props: [
            CatalogProperty(name: "text", type: "string", required: true),
            CatalogProperty(name: "variant", type: "string", description: "\"lead\" | \"caption\" | \"muted\" | \"code\""),
            CatalogProperty(name: "markdown", type: "boolean", description: "Inline **bold**, *italic*, `code`, [links](url); blank lines split paragraphs, \"- \" or \"1. \" start list items"),
        ]),
        CatalogComponent(name: "Metric", description: "One number with a label, e.g. page views this week.", props: [
            CatalogProperty(name: "label", type: "string"),
            CatalogProperty(name: "value", type: "string | number"),
            CatalogProperty(name: "trend", type: "string", description: "\"up\", \"down\" or \"flat\" for an arrow"),
            CatalogProperty(name: "sentiment", type: "string", description: "good | bad | neutral colors the arrow and detail; default good for up, bad for down"),
            CatalogProperty(name: "sparkline", type: data, description: "A small trend line under the number, 7–30 {x, y} rows"),
            CatalogProperty(name: "detail", type: "string", description: "One line under the value, about 40 characters, e.g. \"−12% vs. last week\""),
            CatalogProperty(name: "icon", type: "string", description: icon),
            CatalogProperty(name: "tint", type: "string", description: tint),
        ]),
        CatalogComponent(name: "Delta", description: "A change on its own: an arrow, the value and a label, e.g. \"↓ 60.8% vs. last period\".", props: [
            CatalogProperty(name: "value", type: "string | number", required: true, description: "A number gets a sign and format; a string shows as written"),
            CatalogProperty(name: "sentiment", type: "string", description: "good | bad | neutral; default good when up, bad when down"),
            CatalogProperty(name: "direction", type: "string", description: "up | down | flat; default from the value's sign"),
            CatalogProperty(name: "label", type: "string", description: "Text after the value, e.g. \"vs. last period\""),
            CatalogProperty(name: "format", type: format),
        ]),
        CatalogComponent(name: "Badge", description: "A small status label.", props: [
            CatalogProperty(name: "text", type: "string"),
            CatalogProperty(name: "variant", type: "string", description: "default | secondary | outline | success | warning | destructive"),
        ]),
        CatalogComponent(name: "Alert", description: "A callout for a finding: an anomaly, a drop, a spike.", props: [
            CatalogProperty(name: "type", type: "string", description: "info | success | warning | error"),
            CatalogProperty(name: "title", type: "string"),
            CatalogProperty(name: "message", type: "string"),
        ]),
        CatalogComponent(name: "List", description: "Vertical list; fill it with ListItem children or a repeat over a state array.", props: [
            CatalogProperty(name: "title", type: "string"),
            CatalogProperty(name: "spacing", type: "string | number", description: gap),
        ]),
        CatalogComponent(name: "ListItem", description: "One row: a title, an optional subtitle and a trailing value.", props: [
            CatalogProperty(name: "title", type: "string", required: true),
            CatalogProperty(name: "subtitle", type: "string", description: "One line, about 60 characters; longer text is cut"),
            CatalogProperty(name: "trailing", type: "string", description: "A value on the right, e.g. \"4.2k\""),
            CatalogProperty(name: "badge", type: "string | object", description: "{text, variant} or text, shown after the title; variant as Badge"),
            CatalogProperty(name: "icon", type: "string", description: icon),
            CatalogProperty(name: "tint", type: "string", description: tint),
        ]),
        CatalogComponent(name: "Progress", description: "A bar from 0 to max.", props: [
            CatalogProperty(name: "value", type: "number"),
            CatalogProperty(name: "max", type: "number", description: "default 100"),
            CatalogProperty(name: "label", type: "string"),
            CatalogProperty(name: "tint", type: "string", description: tint),
        ]),
        CatalogComponent(name: "BarChart", description: "Bars over rows of data: top pages, sources, countries.", props: [
            CatalogProperty(name: "data", type: data, description: "Required unless series is given"),
            CatalogProperty(name: "series", type: series, description: "Replaces data: bars side by side, or stacked with mode"),
            CatalogProperty(name: "mode", type: "string", description: "grouped (default) | stacked, with series"),
            CatalogProperty(name: "title", type: "string"),
            CatalogProperty(name: "subtitle", type: "string", description: "A caption under the title, e.g. the date range and unit"),
            CatalogProperty(name: "height", type: "number", description: "points, default 180"),
            CatalogProperty(name: "tint", type: "string", description: tint),
            CatalogProperty(name: "xLabels", type: "number", description: "The most x-axis labels to show, first and last included; default 6"),
            CatalogProperty(name: "unit", type: "string", description: "Appended to y-axis numbers, e.g. \"人\""),
            CatalogProperty(name: "xKey", type: "string", description: "default \"x\""),
            CatalogProperty(name: "yKey", type: "string", description: "default \"y\""),
        ]),
        CatalogComponent(name: "LineChart", description: "A line over rows of data, left to right: the daily trend.", props: [
            CatalogProperty(name: "data", type: data, description: "Required unless series is given"),
            CatalogProperty(name: "series", type: series, description: "Replaces data: one line per series, with a legend"),
            CatalogProperty(name: "title", type: "string"),
            CatalogProperty(name: "subtitle", type: "string", description: "A caption under the title, e.g. the date range and unit"),
            CatalogProperty(name: "height", type: "number", description: "points, default 180"),
            CatalogProperty(name: "tint", type: "string", description: tint),
            CatalogProperty(name: "xLabels", type: "number", description: "The most x-axis labels to show, first and last included; default 6"),
            CatalogProperty(name: "unit", type: "string", description: "Appended to y-axis numbers, e.g. \"人\""),
            CatalogProperty(name: "xKey", type: "string", description: "default \"x\""),
            CatalogProperty(name: "yKey", type: "string", description: "default \"y\""),
        ]),
        CatalogComponent(name: "Table", description: "Rows and columns that line up: every channel against every metric.", props: [
            CatalogProperty(name: "columns", type: "array", required: true, description: "[{key, title, align, width, format, decimals, unit}] or key strings"),
            CatalogProperty(name: "rows", type: "array", required: true, description: "Array of objects keyed by column, or {\"$state\": \"/path\"}"),
            CatalogProperty(name: "limit", type: "number", description: "Show the first N rows behind a control that reveals the rest"),
            CatalogProperty(name: "compact", type: "boolean", description: "Tighter rows"),
            CatalogProperty(name: "moreText", type: "string", description: "The reveal control's text, \"Show all %lld rows\" by default"),
            CatalogProperty(name: "lessText", type: "string", description: "\"Show fewer\" by default"),
        ]),
        CatalogComponent(name: "Image", description: "A remote image.", props: [
            CatalogProperty(name: "src", type: "string", required: true),
            CatalogProperty(name: "alt", type: "string"),
            CatalogProperty(name: "height", type: "number", description: "points, default 160"),
        ]),
        CatalogComponent(name: "Button", description: "Runs its on.press action, e.g. setState.", props: [
            CatalogProperty(name: "label", type: "string"),
            CatalogProperty(name: "variant", type: "string", description: "primary | secondary"),
            CatalogProperty(name: "icon", type: "string", description: icon),
            CatalogProperty(name: "disabled", type: "boolean"),
        ]),
        CatalogComponent(name: "Switch", description: "A toggle; bind checked with $bindState to a state path.", props: [
            CatalogProperty(name: "label", type: "string"),
            CatalogProperty(name: "description", type: "string"),
            CatalogProperty(name: "checked", type: "boolean"),
        ]),
        CatalogComponent(name: "Segmented", description: "Mutually exclusive options; bind value with $bindState and switch sections through visible.", props: [
            CatalogProperty(name: "options", type: "array", required: true, description: "Strings, or [{label, value}]"),
            CatalogProperty(name: "value", type: "string | number", description: "The chosen option; {\"$bindState\": \"/range\"} to store it in state"),
            CatalogProperty(name: "label", type: "string", description: "A caption before the control"),
        ]),
        CatalogComponent(name: "Tabs", description: "A tab row; one child element per tab, the selected one shows.", props: [
            CatalogProperty(name: "tabs", type: "array", required: true, description: "Tab labels, in the order of the children"),
            CatalogProperty(name: "value", type: "string | number", description: "The selected tab's label; {\"$bindState\": \"/tab\"} to store it in state"),
        ]),
        CatalogComponent(name: "Collapsible", description: "A title that folds or reveals its children; open by default false.", props: [
            CatalogProperty(name: "title", type: "string", required: true),
            CatalogProperty(name: "description", type: "string"),
            CatalogProperty(name: "open", type: "boolean", description: "Shown at first; default false"),
        ]),
        // Aliases the renderer accepts.
        CatalogComponent(name: "Divider", description: "Alias of Separator."),
        CatalogComponent(name: "Toggle", description: "Alias of Switch.", props: [
            CatalogProperty(name: "label", type: "string"),
            CatalogProperty(name: "description", type: "string"),
            CatalogProperty(name: "checked", type: "boolean"),
        ]),
    ]

    /// The catalog the validator checks reports against. Only the built-in
    /// state actions are declared: the app registers no custom actions.
    public static let catalog = Catalog(
        name: name,
        components: components,
        actions: [BuiltInCatalog.setState, BuiltInCatalog.pushState, BuiltInCatalog.removeState]
    )

    /// The fields every element may carry besides `type` and `props`, and
    /// the prop expressions, as the guide explains them.
    public static let elementFields = """
    Every element may also carry:
    - children: array of element ids rendered inside it (containers: Card, Stack, Row, Column, Grid, List).
    - visible: a condition that hides the element while it is false, e.g. {"$state": "/showAlert"}, {"$state": "/visits", "gt": 1000}, {"and": [...]}, {"or": [...]}, or "not": true inside a condition.
    - repeat: {"statePath": "/topPages", "key": "path"} renders the element once per item of a state array; inside it {"$item": "path"} reads the item and {"$index": true} its position.
    - on: {"press": {"action": "setState", "params": {"statePath": "/showAlert", "value": false}}} on a Button; the value may also be an array of bindings.
    - watch: {"/visits": {"action": "setState", "params": {...}}} runs an action when a state path changes.
    Props may be expressions instead of literals. State paths are JSON Pointers with a leading slash: {"$state": "/path"}, {"$item": "field"}, {"$index": true}, {"$bindState": "/path"} (two-way, for Switch.checked), {"$cond": {condition}, "$then": value, "$else": value}, {"$template": "Visits: ${/visits}"}.
    """

    /// The vocabulary as compact text for agents: one component per line,
    /// props with their types, `*` marking a required prop.
    public static var text: String {
        var lines = ["Catalog \"\(name)\" — components. Props: name: type, * = required."]
        for component in components {
            let props = component.props
                .map { "\($0.name)\($0.required ? "*" : ""): \($0.type)" }
                .joined(separator: ", ")
            lines.append("\(component.name)(\(props)) — \(component.description)")
        }
        lines.append("Actions on Button (on.press): setState {statePath, value}, pushState {statePath, value}, removeState {statePath, index}.")
        return lines.joined(separator: "\n")
    }
}

