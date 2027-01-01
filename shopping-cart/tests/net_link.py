#!/usr/bin/env python3
"""A bad internet connection on one machine, for tests/net_bench.gd: a UDP relay that delays, jitters and drops packets.
  python3 net_link.py <listen port> <server port> <one-way ms> <jitter ms> <loss 0..1> [stats file]
Guests connect to the listen port. Jitter is random per packet, so packets can also arrive out of order.
The stats file gets one JSON line a second: bytes and packets down (host to guest) and up, in total so far."""
import asyncio, json, random, sys

listen, server = int(sys.argv[1]), int(sys.argv[2])
delay, jitter, loss = float(sys.argv[3]) / 1e3, float(sys.argv[4]) / 1e3, float(sys.argv[5])
out = sys.argv[6] if len(sys.argv) > 6 else None
count = {"down_bytes": 0, "down_packets": 0, "up_bytes": 0, "up_packets": 0}
random.seed(7)


def later(send, data, way):
    count[way + "_bytes"] += len(data) + 28   # with the UDP and IP headers
    count[way + "_packets"] += 1
    if random.random() >= loss:
        asyncio.get_running_loop().call_later(max(0.0, delay + random.uniform(-jitter, jitter)), send, data)


class ToServer(asyncio.DatagramProtocol):
    def __init__(self, front, guest):
        self.front, self.guest, self.ready = front, guest, []
        self.transport = None

    def connection_made(self, transport):
        self.transport = transport
        for d in self.ready:
            later(transport.sendto, d, "up")

    def datagram_received(self, data, addr):
        later(lambda d: self.front.sendto(d, self.guest), data, "down")

    def error_received(self, exc):
        pass


class Front(asyncio.DatagramProtocol):
    def __init__(self):
        self.guests = {}

    def connection_made(self, transport):
        self.transport = transport

    def datagram_received(self, data, addr):
        g = self.guests.get(addr)
        if g is None:
            g = self.guests[addr] = ToServer(self.transport, addr)
            g.ready.append(data)
            loop = asyncio.get_running_loop()
            loop.create_task(loop.create_datagram_endpoint(lambda: g, remote_addr=("127.0.0.1", server)))
        elif g.transport is None:
            g.ready.append(data)
        else:
            later(g.transport.sendto, data, "up")

    def error_received(self, exc):
        pass


async def main():
    await asyncio.get_running_loop().create_datagram_endpoint(Front, local_addr=("127.0.0.1", listen))
    while True:
        await asyncio.sleep(1.0)
        if out:
            with open(out, "w") as f:
                json.dump(count, f)

asyncio.run(main())
