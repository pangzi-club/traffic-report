---
name: traffic-report
description: Show website traffic reports in TrafficReport, a macOS app that renders json-render specs. Use it to push a report you wrote from traffic data (a complete spec or a streamed JSONL patch file), continue or finish a streaming report, list, open or remove reports, read the component vocabulary the app accepts, or bring the window forward — all through the trafficreportctl command. Also use it whenever the user mentions TrafficReport, trafficreportctl, or asks for a traffic report, analytics summary or SEO/performance report to be shown in the app.
metadata:
  bootstrap: "true"
---

# traffic-report

Before any TrafficReport task, run:

```bash
trafficreportctl skill
```

and follow its output. It prints the usage guide that matches the installed
TrafficReport version — run it again after upgrading the app, or when any
output says to.

The guide ends with a line starting `[trafficreportctl:skill] end of guide`. If that
line is missing, the output was truncated: save it to a file and read the file
in parts, for example `trafficreportctl skill > "$TMPDIR/trafficreportctl-skill.md"`.

Every command that talks to the app must run outside the agent sandbox: the
sandbox blocks the local socket. If a command reports that the socket is
blocked, retry it with Full Access — the note in its output says so.

## How a report gets here

You look at the traffic data with your own tools (an analytics API, logs, an
export), aggregate it, and write the report as a json-render spec. The app
renders it natively; it never runs code from the document. The loop is:

1. `trafficreportctl catalog` — what you may use.
2. Write the report file. See [references/report-format.md](references/report-format.md)
   for the shape of a spec and of a JSONL patch stream, with a complete example.
3. `trafficreportctl push "Weekly traffic" report.json --site example.com` —
   the reply lists issues; fix them and push again with `--report <id>`.
4. `trafficreportctl open <id>` to show it in the window; `show` to raise
   the window when the person asks for it. To read a report back,
   `trafficreportctl export <id>` prints its document as JSON; `preview <id>`
   renders a PNG to check the layout.

To stream a report so the person watches it build: push the first lines of a
JSONL stream, `append` further chunks as you produce them, then `finish`.

## Where it connects

`trafficreportctl` talks to the running app over a Unix socket at
`~/Library/Application Support/TrafficReport/agent.sock` (JSON-RPC 2.0, one
message per line). A bare `swift run` binary listens on `agent-bare.sock` in
the same folder instead. `trafficreportctl doctor` prints the path in use and
whether anything listens there. To probe by hand:

```bash
printf '{"jsonrpc":"2.0","id":1,"method":"ping"}\n' | socat - UNIX-CONNECT:"$HOME/Library/Application Support/TrafficReport/agent.sock"
```

## References

- [Report format](references/report-format.md) — the spec shape, the JSONL
  patch stream, expressions, and a complete traffic report example. Read it
  before writing a report.
- [Install or find trafficreportctl](references/install.md) — read when
  `trafficreportctl` is not found, or when the app does not come up.

