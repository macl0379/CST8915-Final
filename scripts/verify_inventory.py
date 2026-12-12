"""Creates two real test orders: one cancelled and one fulfilled.
Run only against an isolated prototype. Does not delete any records.
Keep both AKS port-forward sessions running; do not run other purchases
or manual stock updates during this test.
"""
import json
import os
import time
import urllib.request
import urllib.error
import uuid

FRONT = os.getenv("FRONT_URL", "http://localhost:8080")
ADMIN = os.getenv("ADMIN_URL", "http://localhost:8081")


def request(base, path, method="GET", body=None, expected=200):
    data = None if body is None else json.dumps(body).encode()
    req = urllib.request.Request(base + path, data=data, method=method,
                                 headers={"Content-Type": "application/json"})
    with urllib.request.urlopen(req, timeout=20) as resp:
        if resp.status != expected:
            raise RuntimeError(f"{method} {path}: expected {expected}, got {resp.status}")
        return json.load(resp)


def stock(pid):
    products = request(FRONT, "/api/products")
    return next(p["stock_quantity"] for p in products if p["id"] == pid)


def wait_for_stock(pid, expected):
    for _ in range(60):
        actual = stock(pid)
        if actual == expected:
            print(f"PASS: product {pid} stock = {actual}")
            return
        time.sleep(2)
    raise RuntimeError(f"Expected stock {expected}, got {actual}")


def submit(pid, guest):
    oid = str(uuid.uuid4())
    cart = {"customerId": guest, "requestId": oid,
            "items": [{"productId": pid, "quantity": 1}]}
    for _ in range(2):
        result = request(FRONT, "/api/checkout", "POST", cart, 202)
        if result["orderId"] != oid:
            raise RuntimeError("Wrong order ID")
    for _ in range(60):
        try:
            order = request(ADMIN, "/api/orders/" + oid)
            if order["status"] == "pending":
                return order
            if order["status"] == "cancelled":
                raise RuntimeError("Order cancelled before inventory was reserved")
        except urllib.error.HTTPError as e:
            if e.code != 404:
                raise
        time.sleep(2)
    raise RuntimeError("Reservation did not complete; inspect makeline logs")


def transition(order, status):
    return request(ADMIN, "/api/orders/" + order["id"] + "/status", "PATCH",
                   {"status": status, "version": order["version"]})


def main():
    products = request(FRONT, "/api/products")
    p = next((p for p in products if p["is_active"] and p["stock_quantity"] >= 4), None)
    if p is None:
        raise RuntimeError("Need an active product with at least 4 units")
    pid, before = p["id"], p["stock_quantity"]
    guest = str(uuid.uuid4())
    print(f"Testing product {pid}, initial stock {before}")
    first = submit(pid, guest)
    wait_for_stock(pid, before - 1)
    transition(first, "cancelled")
    wait_for_stock(pid, before)
    second = submit(pid, guest)
    wait_for_stock(pid, before - 1)
    second = transition(second, "processing")
    transition(second, "fulfilled")
    wait_for_stock(pid, before - 1)
    print(f"PASS: cancelled order {first['id']}; fulfilled order {second['id']}")
    print(f"Restart product-service and confirm product {pid} remains at {before - 1}.")


if __name__ == "__main__":
    main()
