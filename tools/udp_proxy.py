"""UDP relay that adds delay, loss and a timed blackout, for network tests."""
import argparse, asyncio, random

p = argparse.ArgumentParser()
p.add_argument("--listen", type=int, required=True)
p.add_argument("--server", type=int, required=True)
p.add_argument("--delay-ms", type=float, default=0, help="added each way")
p.add_argument("--loss", type=float, default=0, help="0..1, each way")
p.add_argument("--blackout", type=float, nargs=2, metavar=("START", "LENGTH"))
a = p.parse_args()


async def main():
    loop = asyncio.get_running_loop()
    start = loop.time()
    upstream = {}

    def send(transport, data, addr=None):
        elapsed = loop.time() - start
        if a.blackout and a.blackout[0] <= elapsed < sum(a.blackout):
            return
        if random.random() < a.loss:
            return
        loop.call_later(a.delay_ms / 1000,
                        lambda: transport.is_closing() or transport.sendto(data, addr))

    class Back(asyncio.DatagramProtocol):
        def __init__(self, client):
            self.client = client

        def datagram_received(self, data, _):
            send(front, data, self.client)

    class Front(asyncio.DatagramProtocol):
        def datagram_received(self, data, addr):
            loop.create_task(forward(data, addr))

    async def forward(data, addr):
        if addr not in upstream:
            upstream[addr] = loop.create_task(loop.create_datagram_endpoint(
                lambda: Back(addr), remote_addr=("127.0.0.1", a.server)))
        transport, _ = await upstream[addr]
        send(transport, data)

    front, _ = await loop.create_datagram_endpoint(Front, local_addr=("127.0.0.1", a.listen))
    await asyncio.Event().wait()


asyncio.run(main())
