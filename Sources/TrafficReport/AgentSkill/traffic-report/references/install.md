# Install or find trafficreportctl

Read this file only when `trafficreportctl` is not found, or when a command
reports that TrafficReport did not come up. For day-to-day work, run
`trafficreportctl skill` and follow its output.

The traffic-report skill depends on the TrafficReport app: the
`trafficreportctl` command is the app's own binary in CLI mode. When the app
runs from its .app bundle it links `~/.local/bin/trafficreportctl` to that
binary at launch, provided `~/.local/bin` exists. This skill itself is
installed and removed by hand in the app's settings (Settings › Agent);
installing links `~/.agents/skills/traffic-report` to the copy inside the
app, so upgrading the app upgrades the skill.

## When `trafficreportctl` is not found

1. Check the link: `ls -l ~/.local/bin/trafficreportctl`. If it is missing and
   `~/.local/bin` does not exist, create that directory and relaunch
   TrafficReport once.
2. If `~/.local/bin` is not on the PATH, add it, or call the binary inside
   the app directly:

   ```bash
   /Applications/TrafficReport.app/Contents/MacOS/TrafficReportApp doctor
   ```

   `doctor` prints the binary path, the socket path, whether an app is
   listening, and where `trafficreportctl` is linked.
3. Every command launches the app when nothing listens on the socket, so a
   missing app is not an error; only a launch that never comes up is, and
   `doctor` says which.

## Two forms, two states

A bare binary (`swift run`, or the executable inside the build directory)
keeps its own report folder and its own socket (`agent-bare.sock`) apart from
the .app's (`agent.sock`). Each `trafficreportctl` form therefore operates on
its own TrafficReport. Use the .app's binary unless you are developing
TrafficReport itself.

