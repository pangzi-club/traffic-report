# Report format

A report is a [json-render](https://github.com/vercel-labs/json-render) spec:
a JSON object that names a root element and a table of elements. The app
renders it with its native catalog; `trafficreportctl catalog` lists the
components and props you may use.

## Spec

```json
{
  "root": "main",
  "state": { "showAlert": true, "topPages": [] },
  "elements": {
    "main": { "type": "Column", "gap": "lg", "children": ["title", "kpis", "switch", "alert"] },
    "title": { "type": "Heading", "props": { "text": "Weekly traffic", "level": "h1" } },
    "kpis": { "type": "Row", "gap": "md", "children": ["visits"] },
    "visits": { "type": "Metric", "props": { "label": "Visits", "value": "12,410", "trend": "down", "detail": "−12% vs. last week" } },
    "switch": { "type": "Switch", "props": { "label": "Show the finding", "checked": { "$bindState": "/showAlert" } } },
    "alert": { "type": "Alert", "visible": { "$state": "/showAlert" }, "props": { "type": "warning", "title": "Bounce rate jumped" } }
  }
}
```

- `root` is the id of the top element; `elements` maps every id to an element.
- An element is `{ "type", "props", "children", "visible", "repeat", "on", "watch" }`.
  Only `type` is required.
- `state` holds values the report reads and writes: toggles, selected ranges,
  arrays a `repeat` walks.
- Keep data aggregated: a chart's `data` is an array of `{ "x", "y" }` rows,
  not raw events. Keep the whole report under a few hundred KB.

## JSONL patch stream

The same report as a stream of RFC 6902 patches, one JSON object per line,
parents before children. The app applies each line as it arrives:

```jsonl
{"op":"add","path":"/root","value":"main"}
{"op":"add","path":"/elements/main","value":{"type":"Column","children":["title","kpis"]}}
{"op":"add","path":"/elements/title","value":{"type":"Heading","props":{"text":"Weekly traffic","level":"h1"}}}
{"op":"add","path":"/state/showAlert","value":true}
{"op":"add","path":"/elements/kpis","value":{"type":"Row","children":["visits"]}}
{"op":"add","path":"/elements/visits","value":{"type":"Metric","props":{"label":"Visits","value":"12,410","trend":"down"}}}
```

Push the first lines, then `append` more chunks, then `finish`. The app
detects the format from the first line: a complete object with `root` or
`elements` is a spec; a line with `op` is a stream.

## Expressions in props

A prop may be a literal or an expression object:

| Expression | Reads |
| --- | --- |
| `{"$state": "/path"}` | a value from `state` (JSON Pointer, leading slash) |
| `{"$item": "field"}` | the current item inside a `repeat` |
| `{"$index": true}` | the current position inside a `repeat` |
| `{"$bindState": "/path"}` | two-way binding, for `Switch.checked` |
| `{"$cond": {condition}, "$then": value, "$else": value}` | a choice; the condition is a visibility condition |
| `{"$template": "Visits: ${/visits}"}` | text with `${path}` placeholders |

A visibility condition is `{"$state": "/showAlert"}` (true when truthy),
`{"$state": "/visits", "gt": 1000}` (`eq`, `neq`, `gt`, `gte`, `lt`, `lte`),
`{"and": [...]}`, `{"or": [...]}`, or `"not": true` inside a condition.

## Complete example

A weekly report with a finding, KPIs, a toggleable alert, a trend chart and
the top sources:

```json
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
```

## What the app does with it

- Renders with the native catalog; unknown components are skipped and listed
  as issues in the `push` reply.
- The window shows the report title itself; do not repeat it as the first
  Heading — open with the headline finding.
- `Metric.detail` wraps to two lines (about 50 characters in a 4-column
  grid) and `ListItem.subtitle` is one line (about 60 characters); longer
  text is cut with an ellipsis. Keep them short and put explanations in
  `Text` elements. A `Grid` of 4 `Metric` leaves about 190 pt per card:
  prefer 2–3 columns when the detail line is long.
- `LineChart` and `BarChart` draw one series of `{x, y}` rows. The x axis
  keeps at most `xLabels` labels (default 6; the first and last always stay),
  so a 30-day trend stays readable without shortening the dates. `unit` is
  appended to the y-axis numbers and `subtitle` is a caption under the title.
  To compare two periods, place two charts in a `Row`, or use a `List` with
  the numbers as `trailing` values.
- An SF Symbol name that does not exist renders as a blank icon.
- `Button` actions: `setState`, `pushState`, `removeState`. No network, no
  custom actions, no code from the document runs.
- `Image.src` loads a remote URL; prefer none unless the person needs one.

