#!/usr/bin/env python3
"""pos-kiosk-kds: one server serves the kiosk, the till and the kitchen; an order placed at the kiosk reaches the kitchen and is charged at the till through a card terminal the app never touches."""
import os
import sys

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "tools"))
from appplayer import AppPlayer  # noqa: E402
from mcpclient import Server  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))
SERVER = os.path.join(HERE, "store_server")
CAP = os.path.join(HERE, "captures")

with Server(["dart", "run", "bin/server.dart"], cwd=SERVER) as s:
    names = s.tool_names()
    assert "payment.charge" in names and not any("pan" in n or "card_number" in n for n in names), names
    assert s.call("menu.list")["menu"]
    # One ticket through the server alone: three orders, one bumped, charged by card.
    for item, price in (("Flat White", 480), ("Cold Brew", 500), ("Sourdough loaf", 650)):
        st = s.call("order.create", {"item": item, "price": price})
        print(f"   kiosk -> order.create  queue={st['queueCount']} notice=\"{st['notice']}\"")
    st = s.call("kitchen.done", {"id": 101})
    print(f"   kds -> kitchen.done  queue={st['queueCount']} notice=\"{st['notice']}\"")
    st = s.call("payment.charge", {"method": "card"})
    print(f"   pos -> payment.charge  takings={st['salesTotal']} approval={st['lastApproval']} notice=\"{st['notice']}\"")
    for line in s.call("terminal.transcript")["lines"]:
        print(f"   {line}")
    # Authorisation latency, five more tickets: the simulator injects 70-160 ms.
    samples = []
    for _ in range(5):
        s.call("order.create", {"item": "Flat White", "price": 480})
        samples.append(s.call("payment.charge", {"method": "card"})["lastRoundTripMs"])
    samples.sort()
    print(f"   authorize round trip, 5 runs: min={samples[0]} median={samples[2]} max={samples[4]} ms  {samples}")

ap = AppPlayer()
ap.register_server("com.makemind.sample.pos", "Mill Lane Coffee", server_dir=SERVER)
ap.restart()
ap.open_server("com.makemind.sample.pos")
ap.wait_text("Add")
ap.wait_text("$0.00")                     # the menu and basket come from the server a moment later
ap.shot(f"{CAP}/01_kiosk_idle.png")
ap.tap("Add")                              # Flat White
ap.wait_text("Order #101 placed")
ap.tap("Add", idx=1)                       # Cold Brew
ap.wait_text("Order #102 placed")
ap.tap("Bakery")
ap.wait_text("Sourdough loaf")
ap.tap("Add")                              # Sourdough loaf
ap.wait_text("Order #103 placed")
ap.expect_text("3 items")
print("   kiosk:", [t for t, r in ap.texts("$") if r[3] > 24][0], "for 3 items ·", [t for t, _ in ap.texts("placed")][0])
ap.shot(f"{CAP}/02_kiosk_ordered.png")
ap.tap("Kitchen")
ap.wait_text("Bump oldest")
ap.wait_text("#103")
ap.expect_text("Sourdough loaf")
print("   kitchen:", [t for t, _ in ap.texts("to make")][0], "·", ", ".join(t for t, _ in ap.texts("#1")))
ap.shot(f"{CAP}/03_kds_queue.png")
ap.tap("Bump oldest")
ap.wait_text("ready")
ap.shot(f"{CAP}/04_kds_one_ready.png")
ap.tap("Till")
ap.wait_text("Card")
ap.shot(f"{CAP}/05_pos_before_charge.png")
ap.tap("Card")
ap.wait_text("Approved")
print("   till:", [t for t, _ in ap.texts("Approved")][0], "· approval", [t for t, _ in ap.texts("(") if t.startswith("A")][0])
ap.shot(f"{CAP}/06_pos_charged.png")
print("pos-kiosk-kds: ordered at the kiosk, finished in the kitchen, charged by card at the till")
