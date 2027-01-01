"""A bad connection for testing: passes UDP along with delay, jitter and loss.
Usage: bad_network.py <listen port> <game port> <delay ms> <jitter ms> <loss 0..1> <seconds to live>"""
import heapq, random, select, socket, sys, time

listen, game, delay, jitter, loss, life = (float(a) for a in sys.argv[1:])
front = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
front.bind(("127.0.0.1", int(listen)))
backs, queue, n = {}, [], 0
end = time.time() + life
rng = random.Random(4)
while time.time() < end:
    wait = max(0, queue[0][0] - time.time()) if queue else 0.2
    for s in select.select([front, *backs.values()], [], [], min(wait, 0.2))[0]:
        try:
            data, who = s.recvfrom(65536)
        except OSError:
            continue
        if s is front:
            if who not in backs:
                backs[who] = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
                backs[who].bind(("127.0.0.1", 0))
            out, to = backs[who], ("127.0.0.1", int(game))
        else:
            out, to = front, next(k for k, v in backs.items() if v is s)
        if rng.random() >= loss:
            n += 1
            heapq.heappush(queue, (time.time() + (delay + rng.random() * jitter) / 1000, n, out, to, data))
    while queue and queue[0][0] <= time.time():
        _, _, out, to, data = heapq.heappop(queue)
        out.sendto(data, to)
