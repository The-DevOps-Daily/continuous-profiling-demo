#!/usr/bin/env python3
"""Stage 1: write seeded request bodies, the vegeta targets file and the test events.

Output: load/bodies/*.json, load/targets.txt, service/testdata/events.json
"""
import json, os, random, uuid

SEED = 20261218
BATCHES = 200
EVENTS_PER_BATCH = 25
rng = random.Random(SEED)
root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

UAS = [
    "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36",
    "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.1 Safari/605.1.15",
    "Mozilla/5.0 (X11; Linux x86_64; rv:133.0) Gecko/20100101 Firefox/133.0",
    "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36 Edg/131.0.0.0",
    "Mozilla/5.0 (iPhone; CPU iPhone OS 18_1 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) CriOS/131.0.6778.73 Mobile/15E148 Safari/604.1",
    "Mozilla/5.0 (Linux; Android 14) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36 OPR/85.0.0.0",
    "okhttp/4.12.0",
    "curl/8.5.0",
    "Mozilla/5.0 (compatible; Googlebot/2.1; +http://www.google.com/bot.html)",
    "python-requests/2.32.3",
    "SomeInternalTool/1.0",
]
UA_WEIGHTS = [30, 14, 10, 8, 8, 4, 8, 4, 6, 4, 4]

def tok(n):
    return "".join(rng.choice("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-") for _ in range(n))

def uid():
    return str(uuid.UUID(int=rng.getrandbits(128), version=4))

PATHS = [
    (lambda: f"/api/v1/orders/{rng.randint(1, 999999)}", 20),
    (lambda: f"/api/v1/orders/{rng.randint(1, 999999)}/items/{rng.randint(1, 50)}", 10),
    (lambda: f"/api/v1/users/{rng.randint(1, 99999)}/sessions/{uid()}", 10),
    (lambda: f"/api/v1/carts/{uid()}?currency=EUR", 10),
    (lambda: f"/api/v1/products?page={rng.randint(1, 40)}&sort=price", 15),
    (lambda: f"/api/v1/password-reset/{tok(32)}", 3),
    (lambda: "/api/v1/search", 12),
    (lambda: f"/v2/invoices/{rng.randint(10000, 99999)}/pdf", 8),
    (lambda: "/healthz", 7),
    (lambda: f"/api/v1/webhooks/{tok(24)}/deliveries/{rng.randint(1, 9999)}", 5),
]

def email():
    user = rng.choice(["ana", "ben", "chris", "dana", "eli", "fran", "gus", "hana"]) + str(rng.randint(1, 9999))
    good = f"{user}@{rng.choice(['example.com', 'mail.example.org', 'corp.example.net'])}"
    r = rng.random()
    if r < 0.02:
        return user + "@localhost"
    if r < 0.03:
        return ""
    return good

def event():
    return {
        "email": email(),
        "method": rng.choices(["GET", "POST", "PUT", "DELETE"], [70, 20, 6, 4])[0],
        "path": rng.choices([p for p, _ in PATHS], [w for _, w in PATHS])[0](),
        "user_agent": rng.choices(UAS, UA_WEIGHTS)[0],
        "status": rng.choices([200, 201, 204, 304, 400, 404, 500, 503], [70, 6, 4, 6, 4, 5, 3, 2])[0],
        "duration_ms": round(rng.lognormvariate(3.0, 0.8), 2),
    }

os.makedirs(f"{root}/load/bodies", exist_ok=True)
targets = []
for i in range(BATCHES):
    path = f"{root}/load/bodies/{i:04d}.json"
    with open(path, "w") as f:
        json.dump([event() for _ in range(EVENTS_PER_BATCH)], f, separators=(",", ":"))
    targets.append(f"POST http://127.0.0.1:8080/v1/events\nContent-Type: application/json\n@load/bodies/{i:04d}.json\n")
with open(f"{root}/load/targets.txt", "w") as f:
    f.write("\n".join(targets))

os.makedirs(f"{root}/service/testdata", exist_ok=True)
with open(f"{root}/service/testdata/events.json", "w") as f:
    json.dump([event() for _ in range(1000)], f, indent=1)
print(f"wrote {BATCHES} bodies x {EVENTS_PER_BATCH} events, targets, 1000 test events (seed {SEED})")
