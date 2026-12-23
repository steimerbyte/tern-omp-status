# tern-omp-status

Tern plugin: **active OMP sessions and their summed output tokens/s in the widget bar**.

One widget (`omp-status/omp`): `N · X t/s` — the number of live OMP sessions and the
summed tokens/s rate, read from the per-session counters the `omp-tps` OMP extension
publishes to `~/.omp/agent/tps/<sessionId>.json`. Hover for a card with the session
count, total rate, timestamp, and the top 5 sessions. Two styles: `text` and `graph`
(120-sample sparkline series).

## Requirements

- Tern 1.0.1
- OMP extension `omp-tps-live.ts`, which writes `~/.omp/agent/tps/<sessionId>.json`
  (`{sessionId, rate, ts}`)

A session counts as live when `rate >= 5` and `ts` is at most 120 seconds old. A
missing, unreadable or malformed counter is treated as "nothing published", never
as an error.

## Install

From a local checkout:

```sh
tern plugin link /path/to/tern-omp-status
```

Or install a copy from GitHub:

```sh
tern plugin install github.com/steimerbyte/tern-omp-status
```

## Widget

Place `omp-status/omp` in the widget bar via the palette ("Edit widgets…") or:

```sh
tern ctl widgets set 'omp-status/omp'
tern ctl widgets set 'omp-status/omp@graph'
```

`@graph` selects the graph style; without a style suffix the default `text` style is
used. `tern ctl widgets set` replaces the whole widget list.

## Layout

| Path | What |
| --- | --- |
| `plugin.toml` | manifest: host plugin `omp-status`, widget `omp-status/omp`, style `status.css` |
| `host.luau` | 1 s poll of `<agent>/tps/*.json`, live filter, card, `text`/`graph` render |
| `status.css` | right-aligns the widget value and reserves width while counts change |

The agent directory comes from `PI_CODING_AGENT_DIR` when set, otherwise
`$HOME/.omp/agent`.

## License

[MIT + NO CLAUDE License (MITNC-1.0)](LICENSE) © 2026 steimerbyte · SPDX: `LicenseRef-MITNC-1.0`

Source-available, not OSI open source. MIT-style terms for everyone except Anthropic, PBC and its affiliates.
