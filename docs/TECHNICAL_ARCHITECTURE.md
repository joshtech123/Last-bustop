# Technical architecture (provisional until M0 passes)

| Part | File | Responsibility |
| --- | --- | --- |
| Rules | `game/sim/match_sim.gd` | Only source of truth for movement and the seat. No nodes or sockets. |
| Session | `game/net/net.gd` | Offline, phone host, headless server or client. Validates who sent what. |
| Server entry | `game/net/server_main.tscn` | Headless server. |
| Presentation | `game/features/` | Touch input, drawing, performance overlay. Decides nothing. |

Clients send two intents: move direction and claim. The server never accepts a position or a result.

**Claims:** the first valid claim opens a 0.5 s window. Everyone who claims inside it is equal and a server-seeded draw picks the winner. The ticket and stamp rules are not part of M0.

**Reconnect:** a random per-session token keeps a slot for 30 s.

**Offline and online** run the same rules file. Offline results never feed online progression (no progression exists yet).

**Not yet proven:** obstacle collision on the server, WebSocket transport, internet hosting, more than two real clients. If this approach fails, evidence is presented before any change of architecture.

Run tests: `python3 tools/net_test.py <godot>` and `<godot> --headless --path game -s res://tests/sim_test.gd`.
