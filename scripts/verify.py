"""Run only in an isolated demo environment. Creates 4 actual orders.
Use after ASA is running; does not remove data; compares the entire current dataset.
"""

import json
import os
import time
import uuid
import urllib.request
import urllib.error
from collections import defaultdict

FRONT = os.getenv("FRONT_URL", "http://localhost:8080")
ADMIN = os.getenv("ADMIN_URL", "http://localhost:8081")


def request(base, path, method="GET", body=None, expected=200):
    payload = None if body is None else json.dumps(body).encode()

    req = urllib.request.Request(
        base + path,
        data=payload,
        method=method,
        headers={"Content-Type": "application/json"}
    )

    with urllib.request.urlopen(req, timeout=20) as r:
        assert r.status == expected, (method, path, r.status)
        return json.load(r)


def await_order(order_id):
    for _ in range(30):
        try:
            return request(ADMIN, "/api/orders/" + order_id)

        except urllib.error.HTTPError as e:
            if e.code != 404:
                raise

        time.sleep(2)

    raise RuntimeError(
        "Order did not persist; check Service Bus and makeline logs"
    )


def status(order, value):
    return request(
        ADMIN,
        "/api/orders/" + order["id"] + "/status",
        "PATCH",
        {
            "status": value,
            "version": order["version"]
        }
    )


def main():
    products = request(FRONT, "/api/products")
    categories = request(FRONT, "/api/categories")

    assert len(products) == 50 and len(categories) == 12, \
        "Unexpected catalogue size"

    guest = str(uuid.uuid4())
    selected = {}

    # Select an active product with sufficient stock from each category.
    for p in products:
        if p["is_active"] and p["stock_quantity"] >= 2:
            selected.setdefault(p["category_id"], p)

    assert len(selected) == 3, "Expected three parent categories"

    orders_before = request(ADMIN, "/api/orders")

    if orders_before:
        raise SystemExit(
            "Run in a fresh isolated demo database with no orders; "
            "otherwise reconcile manually."
        )

    # Create four orders, including one that will be cancelled.
    for index, p in enumerate([
        *selected.values(),
        next(iter(selected.values()))
    ]):
        oid = str(uuid.uuid4())

        cart = {
            "customerId": guest,
            "requestId": oid,
            "items": [
                {
                    "productId": p["id"],
                    "quantity": 2,
                    "price_cents": 1
                }
            ]
        }

        response = request(
            FRONT,
            "/api/checkout",
            "POST",
            cart,
            202
        )

        assert response["orderId"] == oid

        # Resubmit the first order to verify duplicate protection.
        if index == 0:
            request(FRONT, "/api/checkout", "POST", cart, 202)

        order = await_order(oid)

        # Verify the backend used the actual catalogue price.
        assert order["subtotalCents"] == int(p["price_cents"]) * 2

        if index == 3:
            order = status(order, "cancelled")
        else:
            order = status(
                status(order, "processing"),
                "fulfilled"
            )

        print(
            order["id"],
            order["status"],
            order["subtotalCents"]
        )

    records = request(ADMIN, "/api/orders")

    assert len(records) == 4, \
        "Duplicate or missing persisted order"

    expected = defaultdict(lambda: [0, 0])

    # Independently calculate expected results from persisted orders.
    for o in records:
        if o["status"] == "fulfilled":
            for i in o["items"]:
                e = expected[i["categoryId"]]
                e[0] += i["lineTotalCents"]
                e[1] += i["quantity"]

    print("Expected from orders:", dict(expected))

    # Allow Stream Analytics and Blob Storage time to process events.
    for _ in range(60):
        try:
            result = request(
                ADMIN,
                "/api/analytics/revenue"
            )

            actual = {
                r["category_id"]: [
                    r["revenueCents"],
                    r["unitsSold"]
                ]
                for r in result["categories"]
            }

            if actual == dict(expected):
                print(
                    "PASS: actual Azure analytics equals "
                    "persisted fulfilled line items"
                )
                print(json.dumps(result, indent=2))
                return

            print("Waiting for matching analytics output:", actual)

        except urllib.error.HTTPError as e:
            print("Analytics unavailable", e.code)

        time.sleep(10)

    raise SystemExit(
        "Analytics did not match. Check ASA input, query, "
        "watermarks, Blob output and historical rows."
    )


if __name__ == "__main__":
    main()