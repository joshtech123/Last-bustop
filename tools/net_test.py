"""Headless server plus two scripted clients over real UDP sockets.
Usage: python3 tools/net_test.py /path/to/godot"""
import pathlib, re, subprocess, sys, tempfile, time, os

godot = sys.argv[1]
root = pathlib.Path(__file__).resolve().parent.parent
failed = []


def run(label, port, proxy_args, seconds, blackout=False):
    logs = pathlib.Path(tempfile.mkdtemp())
    procs = []

    def start(name, cmd):
        f = open(logs / name, "w")
        proc = subprocess.Popen(cmd, stdout=f, stderr=subprocess.STDOUT)
        procs.append(proc)
        return proc

    base = [godot, "--headless", "--path", str(root / "game")]
    server = start("server", base + ["res://net/server_main.tscn", "--", f"--port={port}"])
    time.sleep(2)
    # Client "b" always goes through the proxy; "a" connects directly.
    start("proxy", [sys.executable, str(root / "tools/udp_proxy.py"), "--listen", str(port + 1),
                    "--server", str(port)] + proxy_args)
    time.sleep(0.5)
    bots = [start(n, base + ["res://tests/bot_client.tscn", "--", f"--port={pt}",
                             f"--name={n}", f"--seconds={seconds}"])
            for n, pt in (("a", port), ("b", port + 1))]
    time.sleep(seconds - 3)
    rss = cpu = None
    if os.path.exists(f"/proc/{server.pid}/status"):
        status = open(f"/proc/{server.pid}/status").read()
        rss = int(re.search(r"VmRSS:\s+(\d+)", status).group(1)) / 1024
        fields = open(f"/proc/{server.pid}/stat").read().rsplit(")", 1)[1].split()
        cpu = (int(fields[11]) + int(fields[12])) / os.sysconf("SC_CLK_TCK") / (seconds - 0.5) * 100
    for b in bots:
        b.wait(timeout=60)
    for proc in procs:
        proc.kill()
    text = {n: (logs / n).read_text() for n in ("server", "a", "b", "proxy")}

    def check(ok, what):
        print(("PASS " if ok else "FAIL ") + f"[{label}] {what}")
        if not ok:
            failed.append(what)

    winners = [re.findall(r"winner round=1 slot=(\d)", text[n]) for n in "ab"]
    check(bool(winners[0]) and winners[0] == winners[1], f"both clients see one winner {winners}")
    check("claim accepted" in text["a"] and "claim duplicate" in text["a"], "duplicate claim rejected")
    check(text["server"].count("result=accepted") == 2, "both claims reached the same claim window")
    check(all(re.search(r"end slot=\d .*players=2", text[n]) for n in "ab"), "both end with two players")
    check("SCRIPT ERROR" not in "".join(text.values()), "no script errors")
    if blackout:
        slots = re.findall(r"Joined as P(\d)", text["b"])
        check(len(slots) >= 2 and len(set(slots)) == 1, f"client b rejoins same slot {slots}")
        check("SERVER rejoined" in text["server"], "server logs the rejoin")
    for n in "ab":
        for line in text[n].splitlines():
            if " end " in line or "status" in line:
                print("   ", line)
    if rss:
        print(f"    server memory {rss:.0f} MB, average CPU {cpu:.1f}% of one core")
    if any(f for f in failed):
        print(text["server"][-1500:], text["b"][-1500:])


run("clean", 25100, [], 16)
run("200ms rtt, 3% loss", 25200, ["--delay-ms", "100", "--loss", "0.03"], 18)
run("10s blackout", 25300, ["--blackout", "9", "10"], 30, blackout=True)
sys.exit(1 if failed else 0)
