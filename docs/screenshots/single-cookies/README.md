# Selling cookies one at a time — screenshot set

These screenshots use demo data to show how Sweet Whisk works when every cookie is stocked and sold individually. All names, orders and figures are fictional.

The set is available in **English** (`en/`) and **Portuguese (Portugal)** (`pt/`). Files are 780 × 1688 px (390 × 844 phone layout at 2×) and are generated from the real app widgets by `tool/screenshot_single_cookies_test.dart`, using the demo seed in `test/support/single_cookie_seed.dart`.

## The setup shown

- Each cookie is a stock item with **Unit = cookie** and **Plural unit = cookies** (Portuguese: **unidade** / **unidades**), **Allow decimal quantities = off**, and a default price per cookie (€1.50 for chocolate chip).
- Stock is added as a number of individual cookies with the total cost of that bake. In the demo, chocolate chip cookies are added as 24 cookies for €18.00, then 24 cookies for €21.60: 48 cookies worth €39.60, a weighted average of €0.825 per cookie.
- Order **#0003** contains 24 chocolate chip cookies at €1.50 each and 12 double chocolate cookies at €1.80 each. Half of the chocolate chip line has been delivered: 12 reserved, 12 delivered, 12 remaining. The double chocolate line is fully delivered.
- The monthly report counts sales and cost on delivery dates.

## Files (both `en/` and `pt/`)

| File | Screen | What it shows |
|---|---|---|
| `01-item-setup.png` | Edit item | Unit set to `cookie` / `unidade`, plural unit `cookies` / `unidades`, decimal quantities off, default price €1.50 |
| `02-inventory.png` | Inventory | Three cookie items counted in single units: on hand, reserved and available |
| `03-item-detail.png` | Item detail | 18 chocolate chip cookies on hand, 12 reserved, 6 available; stock value €14.85; average cost €0.83 per cookie; 12 reserved for order #0003 |
| `04-item-history.png` | Item detail (scrolled) | Stock history: 24 cookies added for €18.00 and 24 for €21.60; deliveries of 12, 6 and 12 cookies |
| `05-orders.png` | Orders | Partial order #0003 with “Still to deliver: 12 cookies Chocolate chip cookies”; upcoming order #0004 with 12 cookies reserved |
| `06-order-partial.png` | Order detail | Ordered / reserved / delivered / remaining counts in single cookies, at €1.50 and €1.80 per cookie, with Reserve and Deliver actions |
| `07-order-totals.png` | Order detail (scrolled) | Deliveries (12 + 12 cookies), projected profit €24.48, order value €57.60, estimated total cost €33.12, profit so far €16.38, and closing actions |
| `08-reports.png` | Reports | December 2026: sales €87.00, cost of goods €49.53, gross profit €37.47, margin 43.1%, plus profit per cookie type |

## Exact figures in the demo

| Item | On hand | Reserved | Available | Avg. cost |
|---|---:|---:|---:|---:|
| Chocolate chip cookies | 18 | 12 | 6 | €0.83 |
| Double chocolate cookies | 12 | 6 | 6 | €1.11 |
| Oat & raisin cookies | 14 | 6 | 8 | €0.80 |

Order #0003 (24 chocolate chip @ €1.50 + 12 double chocolate @ €1.80 = €57.60):

- Delivered so far: €39.60 sales, €23.22 cost, €16.38 profit
- Remaining: 12 chocolate chip cookies worth €18.00, estimated cost €9.90
- Projected profit: **€24.48**

December 2026 report: €87.00 sales − €49.53 cost = **€37.47 gross profit** (43.1% margin).

## Sharing

The zipped copy sits next to this folder at `docs/screenshots/SweetWhisk-individual-cookies-screenshots.zip` and contains the `en/`, `pt/` and this `README.md` in one archive.
