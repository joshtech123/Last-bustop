# Defects and known limitations

| ID | Severity | Item | Plan |
| --- | --- | --- | --- |
| L1 | High | No client prediction: your own movement lags by the round trip | Gate 1 / 6 |
| L2 | High | Traffic and reconnect token are not encrypted | Before any internet server |
| L3 | Medium | No rate limiting on client messages | Before any internet server |
| L4 | Medium | Rules use a flat bounded floor; server collision unproven | Gate 1 |
| L5 | Medium | A claim arriving more than 0.5 s after the first loses, so large latency gaps matter | Measure, then revisit |
| L6 | Medium | Phone-hosted match ends if the host leaves or the app is backgrounded | Test setup only |
| L7 | Low | Rejoin works only while the app stays open, within 30 s | Gate 6 |
| L8 | Low | Join needs a typed address | Gate 6 room codes |
