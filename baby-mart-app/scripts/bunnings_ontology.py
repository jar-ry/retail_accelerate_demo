"""The Bunnings Warehouse Business Ontology, for the Agent Context demo.

The domain "SE Workflow.Bunnings Warehouse": what a Bunnings data team's words
mean (sales, stock, store performance, trade) and the rules for using them,
written in plain English for an audience that knows the data better than the
business. scripts/gen_agent_context_sql.py --demo bunnings turns this into
BUNNINGS.BUILD_BUNNINGS_CONTEXT (sql/63), which builds it.

The ontology carries business meaning only. It deliberately says nothing about
how the tables are built (FACT_STOCK_WEEKLY's state subtotal rows), nor anything
that would send an agent looking for it (no "in the stores", no distribution
centres): that is table knowledge, which Cortex Sense reads from the tables and
views. The demo's third preset (drill-kit stock) shows the difference.
"""

PARENT = "SE Workflow"
DOMAIN = "Bunnings Warehouse"
DOMAIN_DESC = ("How Bunnings reads its stores, sales and stock: comparable store growth, trade and DIY "
               "customers, the weekly stock count, and the rules for comparing them.")

B = "BABY_MART_DEMO.BUNNINGS"
SV = f"{B}.SV_BUNNINGS"

# name, kind, description, synonyms, formula (METRIC only)
NODES = [
    ("Store", "ENTITY",
     "A Bunnings warehouse or small-format store where customers shop, e.g. Bunnings Geelong. Each Store is in one "
     "State, has a Store Format and an open date, and in any year is either a Comparable Store or a New Store.",
     ["warehouse", "site", "branch"], None),
    ("Product", "ENTITY",
     "Something Bunnings sells, e.g. a Ryobi 18V ONE+ Drill Driver Kit. Each Product has a brand and sits in one "
     "Department.",
     ["item", "SKU", "line"], None),
    ("Customer", "ENTITY",
     "Someone who buys from Bunnings: either a DIY customer, doing a job at home, or a Trade customer buying for "
     "work on a PowerPass account.",
     ["shopper"], None),
    ("State", "DIMENSION",
     "The Australian state a Store is in: VIC, NSW, QLD or WA.",
     ["region"], None),
    ("Store Format", "DIMENSION",
     "The kind of store: Warehouse (the full-size store with the full range) or Small Format (a smaller city store).",
     ["format"], None),
    ("Department", "DIMENSION",
     "The part of the store a Product belongs to: Tools, Paint, Garden, Outdoor Living, Building Materials, "
     "Plumbing, Electrical & Lighting, or Storage & Cleaning.",
     ["category", "aisle"], None),
    ("Customer Type", "DIMENSION",
     "Whether a sale was to a DIY customer or a Trade customer (builders, tradies and businesses buying on a "
     "PowerPass account).",
     ["DIY or trade", "channel"], None),
    ("Financial Year", "DIMENSION",
     "Bunnings reports by financial year, July to June: FY2026 runs from 1 July 2025 to 30 June 2026. FY2027 is "
     "the year in progress.",
     ["FY", "fiscal year"], None),
    ("Sales", "METRIC",
     "What customers paid, in AUD, excluding GST and net of returns. Shelf prices include 10% GST, so sales are "
     "always reported without it.",
     ["revenue", "turnover", "trading"], "SUM(SALES_EX_GST)"),
    ("Units Sold", "METRIC",
     "How many units customers bought, net of returns.",
     ["volume", "units"], "SUM(UNITS_SOLD)"),
    ("Sales Growth", "METRIC",
     "How much Sales changed on the year before, as a %: this year's Sales divided by last year's, minus one. For "
     "a store or a group of stores it is measured on Comparable Stores only.",
     ["growth", "year-on-year growth", "YoY", "grew"],
     "SUM(SALES_EX_GST) this year / SUM(SALES_EX_GST) last year - 1, Comparable Stores only"),
    ("Trade Share of Sales", "METRIC",
     "The share of Sales made to Trade customers (PowerPass), as a %: Trade Sales divided by all Sales.",
     ["trade share", "trade mix", "PowerPass share"],
     "SUM(SALES_EX_GST WHERE CUSTOMER_TYPE = 'TRADE') / SUM(SALES_EX_GST) * 100"),
    ("Average Selling Price", "METRIC",
     "Sales divided by Units Sold: what a unit sold for on average, in AUD ex GST.",
     ["ASP", "average price"], "SUM(SALES_EX_GST) / SUM(UNITS_SOLD)"),
    ("Sales per Square Metre", "METRIC",
     "A store's Sales divided by its trading floor area in square metres: how hard the floor space works. It is "
     "how Bunnings ranks store performance.",
     ["sales per sqm", "sales density", "store performance", "performed best", "best performing",
      "top performing", "performance"],
     "SUM(SALES_EX_GST) / TRADING_AREA_SQM, per store over the period"),
    ("Stock on Hand", "METRIC",
     "How many units of a Product Bunnings has at the latest weekly stock count. It is a snapshot: take the "
     "latest count, never add up counts from different weeks.",
     ["stock", "inventory", "SOH", "in stock", "stock levels"],
     "SUM(UNITS_ON_HAND) at the latest COUNT_DATE"),
    ("Units on Order", "METRIC",
     "Units ordered from a supplier that have not arrived yet.",
     ["on order", "open orders"], "SUM(UNITS_ON_ORDER) at the latest COUNT_DATE"),
    ("Weeks of Cover", "METRIC",
     "How many weeks the Stock on Hand would last at the recent rate of sale: Stock on Hand divided by average "
     "weekly Units Sold.",
     ["cover", "stock cover"], "Stock on Hand / average weekly Units Sold"),
    ("Store Performance", "POLICY",
     "Stores are compared on Sales per Square Metre, never on total sales: a bigger warehouse always sells more, "
     "so total sales only ranks stores by size. 'Best performing' means highest Sales per Square Metre.",
     ["store ranking rule", "performance rule"], None),
    ("Comparable Store", "POLICY",
     "A store counts in a growth comparison only if it traded for the whole of both years, i.e. it opened before "
     "the earlier year began. A store that opened during last year grew from a part year, so it is left out.",
     ["comp store", "like-for-like store", "comparable stores"], None),
    ("Latest Stock Count", "POLICY",
     "Stock is counted every Sunday. Report stock from the latest count only: adding up counts from different "
     "weeks counts the same units again.",
     ["stock snapshot rule"], None),
    ("Sales Reported ex GST", "POLICY",
     "Sales are always reported in AUD excluding GST (the shelf price divided by 1.1) and net of returns.",
     ["ex GST rule"], None),
    ("PowerPass", "TERM",
     "Bunnings' account for trade customers: builders, tradies and businesses. A PowerPass sale is a Trade sale.",
     ["trade account", "PowerPass card", "trade customers"], None),
    ("New Store", "TERM",
     "A store that opened during one of the years being compared. It is not a Comparable Store until it has "
     "traded for the whole of the earlier year.",
     ["new warehouse", "store opening"], None),
]

# source, target, type
RELS = [
    ("State", "Store", "CLASSIFIES"),
    ("Store Format", "Store", "CLASSIFIES"),
    ("Department", "Product", "CLASSIFIES"),
    ("Customer Type", "Customer", "CLASSIFIES"),
    ("Sales", "Store", "MEASURES"),
    ("Sales Growth", "Store", "MEASURES"),
    ("Units Sold", "Product", "MEASURES"),
    ("Stock on Hand", "Product", "MEASURES"),
    ("Units on Order", "Product", "MEASURES"),
    ("Trade Share of Sales", "Customer", "MEASURES"),
    ("Sales", "Sales Growth", "DERIVES"),
    ("Sales", "Trade Share of Sales", "DERIVES"),
    ("Sales", "Average Selling Price", "DERIVES"),
    ("Units Sold", "Average Selling Price", "DERIVES"),
    ("Stock on Hand", "Weeks of Cover", "DERIVES"),
    ("Units Sold", "Weeks of Cover", "DERIVES"),
    ("Sales", "Sales per Square Metre", "DERIVES"),
    ("Sales per Square Metre", "Store", "MEASURES"),
    ("Store Performance", "Sales per Square Metre", "APPLIES_TO"),
    ("Comparable Store", "Sales Growth", "APPLIES_TO"),
    ("Latest Stock Count", "Stock on Hand", "APPLIES_TO"),
    ("Latest Stock Count", "Units on Order", "APPLIES_TO"),
    ("Latest Stock Count", "Weeks of Cover", "APPLIES_TO"),
    ("Sales Reported ex GST", "Sales", "APPLIES_TO"),
    ("PowerPass", "Customer Type", "RELATED_TO"),
    ("New Store", "Comparable Store", "RELATED_TO"),
    ("Financial Year", "Sales Growth", "RELATED_TO"),
]


def table(fqn):
    return {"refType": "TABLE", "fqn": fqn, "objectName": fqn.split(".")[-1]}


def view():
    return {"refType": "SEMANTIC_VIEW", "fqn": SV, "objectName": SV.split(".")[-1]}


def sub(kind, entity, name):
    return {"refType": "SEMANTIC_VIEW", "fqn": SV, "subObjectType": kind, "subObjectName": name, "entityQualifier": entity}


D, R = "DESCRIBES", "RELATED_SEMANTIC_VIEW"
REPS = {
    "Store": [(table(f"{B}.DIM_STORE"), D), ({"refType": "SEMANTIC_VIEW", "fqn": SV, "subObjectType": "ENTITY", "subObjectName": "STORES"}, R)],
    "Product": [(table(f"{B}.DIM_PRODUCT"), D), ({"refType": "SEMANTIC_VIEW", "fqn": SV, "subObjectType": "ENTITY", "subObjectName": "PRODUCTS"}, R)],
    "Customer": [(sub("DIMENSION", "SALES", "CUSTOMER_TYPE"), R)],
    "State": [(sub("DIMENSION", "STORES", "STATE"), R)],
    "Store Format": [(sub("DIMENSION", "STORES", "STORE_FORMAT"), R)],
    "Department": [(sub("DIMENSION", "PRODUCTS", "DEPARTMENT"), R)],
    "Customer Type": [(sub("DIMENSION", "SALES", "CUSTOMER_TYPE"), R)],
    "Financial Year": [(sub("DIMENSION", "SALES", "FISCAL_YEAR"), R)],
    "Sales": [(sub("METRIC", "SALES", "TOTAL_SALES"), R)],
    "Units Sold": [(sub("METRIC", "SALES", "TOTAL_UNITS_SOLD"), R)],
    "Sales Growth": [(view(), R)],
    "Trade Share of Sales": [(view(), R)],
    "Average Selling Price": [(view(), R)],
    "Sales per Square Metre": [(sub("FACT", "STORES", "TRADING_AREA"), R)],
    "Store Performance": [(table(f"{B}.DIM_STORE"), D)],
    "Stock on Hand": [(sub("METRIC", "STOCK", "TOTAL_UNITS_ON_HAND"), R)],
    "Units on Order": [(sub("METRIC", "STOCK", "TOTAL_UNITS_ON_ORDER"), R)],
    "Weeks of Cover": [(view(), R)],
    "Comparable Store": [(sub("DIMENSION", "STORES", "OPEN_DATE"), R)],
    "Latest Stock Count": [(table(f"{B}.FACT_STOCK_WEEKLY"), D)],
    "Sales Reported ex GST": [(table(f"{B}.FACT_SALES_WEEKLY"), D)],
    "PowerPass": [(sub("DIMENSION", "SALES", "CUSTOMER_TYPE"), R)],
    "New Store": [(sub("DIMENSION", "STORES", "OPEN_DATE"), R)],
}


if __name__ == "__main__":
    # The same pre-write gate as the Baby Mart build.
    import build_category_ontology as gate
    gate.NODES, gate.RELS, gate.REPS = NODES, RELS, REPS
    problems = gate.check_spec()
    print("Gate BLOCK:\n  " + "\n  ".join(problems) if problems else
          f"Gate passed: {len(NODES)} nodes, {len(RELS)} relationships, {sum(len(v) for v in REPS.values())} representations")
