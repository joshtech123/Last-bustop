# M0 test plan

## Criteria and status

| Criterion | Target | Status |
| --- | --- | --- |
| Rules reject invalid, duplicate, late claims | all | Passed in cloud |
| Two headless clients see one winner | same on both | Passed in cloud (loopback) |
| 200 ms round trip, 3% loss | state matches | Passed in cloud (simulated) |
| 10 s data loss | same slot within 5 s of return | Passed in cloud (simulated) |
| Server resources | recorded | 98 MB, about 2% of one cloud core, two clients, test room only |
| APK builds | exists | Passed: build 1, 28.3 MB, arm64, debug-signed |
| Web export | recorded | Builds; menu loads in desktop headless Chromium only. Phone browser: awaiting test |
| APK installs and runs | on Infinix X6880 | Awaiting phone test |
| Offline in airplane mode | playable | Awaiting phone test |
| Frame rate, 30 FPS baseline | 10 min, p95 <= 34 ms, p99 <= 50 ms | Awaiting phone test |
| Frame rate, 60 FPS target | p95 <= 17 ms (goal, not a gate) | Awaiting phone test |
| Memory, APK size, start time | recorded; < 600 MB, < 150 MB, < 15 s | Awaiting phone test |
| Two real devices, claims, reconnect, latency | as above | Awaiting phone test |
| Internet server, two regions | round trip recorded | Blocked: no approved free host |
| WebSocket and web multiplayer | recorded | Not built |
| Licensed animated character | approved on phone | Not built |

## Phone steps

1. Open the repository's **Releases** page, download `last-bus-m0.apk`, allow installing from your browser, install.
2. Turn on airplane mode. Open the app, **Play offline**. Drag on the left to move; walk to the yellow box and press **CLAIM SEAT**.
3. Tap **Record 10 min**, keep moving, then **Copy report** and paste it back. Repeat with the cap set to 30.
4. Note the phone's full memory use from Android's developer options (Memory, or Running services). The in-app figure covers the engine only.
5. Two devices: turn on the hotspot on your phone, connect the second device to it, tap **Host on this phone**, then on the second device enter the address shown and tap **Join**.
6. Both walk to the box and claim together. Both screens must name the same winner.
7. Claim from far away: it must say out of range.
8. On the second device turn Wi-Fi off for 10 s, then on. It must return as the same player number.

The second device must be Android with a 64-bit processor.

Phone hosting tests two real devices at no cost. It does not test an internet server or mobile-data latency.
