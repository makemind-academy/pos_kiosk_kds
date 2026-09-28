# pos-kiosk-kds

One server serves the kiosk, the till and the kitchen; an order placed at the kiosk reaches the kitchen and is charged at the till through a card terminal the app never touches.

Article: [one-chip-three-terminals](https://makemind.dev/en/build/one-chip-three-terminals)

## What is here

- `store_server/` — Dart MCP server (`mcp_server` from pub.dev). It owns the order, sales and terminal state and serves the app's pages as `ui://` resources.
- `store_bundle.mbd/` — the menu's photographs and the app manifest. No build step.
- `terminal_sim/` — C program standing in for the card terminal's secure endpoint, built by `verify.sh`. It answers with an approval code and the last four digits, and nothing else.
- `captures/` — screenshots taken from AppPlayer by `verify.py`.
- `verify.py`, `verify.sh` — the check.

```
terminal_sim (C)              store_server (Dart · mcp_server)          AppPlayer
  card endpoint  ──stdio──▶     order · sales · terminal state  ──MCP──▶  ui://app
  approves only                 one app, three routes                     ui://pages/{kiosk,pos,kds}
```

The three stations are **routes of one application**, not three loose documents: that is why they share a theme none of them declares, and why the player shows them as three tabs rather than needing three apps.

## Open it in AppPlayer

Add a server app with command `dart`, arguments `run bin/server.dart`, working directory `store_server/`. Three tabs: Order, Till, Kitchen.

## Verify

```bash
bash verify.sh
```

Needs AppPlayer with the debug MCP on (see `tools/README.md`). The script builds the terminal, drives the player through the three tabs, asserts the claim at the top of this file, and writes `captures/`.
