-- =============================================================================
-- Pipeline: the procedures the core task graph runs (the graph itself is in
-- the RETAIL_SERVE project, next to the dbt project it calls).
--
--   GENERATE('BASELINE')  rebuilds all bronze history (2024-07-01 .. 2026-05-07)
--                         with the original Baby Mart generators' seeds, so the
--                         data matches the Baby Mart app's.
--   GENERATE('NEXT_DAY')  the drip: lands the next business day in bronze,
--                         with any planted issues switched on.
--   DQ_GATE(stage, db)    evaluates every expectation in a layer, records the
--                         results, and fails when a blocking one is violated.
--   FINALIZE_RUN()        records the run and emails the owner on failure.
-- =============================================================================

DEFINE SCHEMA PLATFORM.PIPELINE
    WITH MANAGED ACCESS
    COMMENT = 'Core pipeline: generators and drip, data-quality gates, finalizer, dbt project, task graph.';

DEFINE TABLE PLATFORM.PIPELINE.PLANTED_ISSUE (
    ISSUE       VARCHAR NOT NULL COMMENT 'DUPLICATE_LINES, UNKNOWN_STORE, NULL_SKU, NEGATIVE_STOCK or LATE_STOCK_FILE.',
    ENABLED     BOOLEAN NOT NULL,
    DESCRIPTION VARCHAR,
    CHANGED_BY  VARCHAR,
    CHANGED_AT  TIMESTAMP_LTZ
)
COMMENT = 'Switches for data problems the drip plants in bronze, for data-quality demos. Change with SET_PLANTED_ISSUE.';

DEFINE PROCEDURE PLATFORM.PIPELINE.SET_PLANTED_ISSUE(ISSUE VARCHAR, ENABLED BOOLEAN)
RETURNS VARCHAR
LANGUAGE SQL
COMMENT = 'Turn a planted data issue on or off for the next drips. ISSUE = ALL with ENABLED = FALSE clears every issue.'
EXECUTE AS OWNER
AS
$$
DECLARE
    issue_name VARCHAR DEFAULT UPPER(TRIM(ISSUE));
    known NUMBER;
    known_list VARCHAR;
BEGIN
    IF (issue_name = 'ALL' AND NOT ENABLED) THEN
        UPDATE PLATFORM.PIPELINE.PLANTED_ISSUE SET ENABLED = FALSE, CHANGED_BY = CURRENT_USER(), CHANGED_AT = CURRENT_TIMESTAMP();
        RETURN 'All planted issues are off.';
    END IF;
    SELECT COUNT(*) INTO :known FROM PLATFORM.PIPELINE.PLANTED_ISSUE WHERE ISSUE = :issue_name;
    IF (known = 0) THEN
        SELECT LISTAGG(ISSUE, ', ') WITHIN GROUP (ORDER BY ISSUE) INTO :known_list FROM PLATFORM.PIPELINE.PLANTED_ISSUE;
        RETURN 'Unknown issue ' || issue_name || '. Known: ' || COALESCE(known_list, 'none yet: run a drip first') || '.';
    END IF;
    UPDATE PLATFORM.PIPELINE.PLANTED_ISSUE
       SET ENABLED = :ENABLED, CHANGED_BY = CURRENT_USER(), CHANGED_AT = CURRENT_TIMESTAMP()
     WHERE ISSUE = :issue_name;
    RETURN issue_name || IFF(ENABLED, ' is on from the next drip.', ' is off.');
END;
$$;

DEFINE PROCEDURE PLATFORM.PIPELINE.CLEAR_PLANTED_DATA()
RETURNS VARIANT
LANGUAGE SQL
COMMENT = 'Demo recovery: turns every planted issue off and removes the rows they planted (store S999, missing SKUs, negative stock) from bronze and silver. Then retry the failed run: EXECUTE TASK GRAPH PLATFORM.PIPELINE.DRIP_GRAPH RETRY LAST.'
EXECUTE AS OWNER
AS
$$
DECLARE
    pos_bronze NUMBER;
    pos_silver NUMBER;
    pos_conformed NUMBER;
    stock_bronze NUMBER;
    stock_silver NUMBER;
    stock_conformed NUMBER;
BEGIN
    UPDATE PLATFORM.PIPELINE.PLANTED_ISSUE SET ENABLED = FALSE, CHANGED_BY = CURRENT_USER(), CHANGED_AT = CURRENT_TIMESTAMP();
    DELETE FROM RETAIL_BRONZE.POS.SALES_LINE WHERE _BATCH_ID LIKE 'DRIP-%' AND (STORE_CODE = 'S999' OR SKU IS NULL);
    pos_bronze := SQLROWCOUNT;
    DELETE FROM RETAIL_SILVER.STAGING.STG_POS__SALES_LINES WHERE _BATCH_ID LIKE 'DRIP-%' AND (STORE_CODE = 'S999' OR SKU IS NULL);
    pos_silver := SQLROWCOUNT;
    DELETE FROM RETAIL_SILVER.CONFORMED.FCT_SALES_LINES WHERE STORE_KEY = 999 OR PRODUCT_KEY IS NULL;
    pos_conformed := SQLROWCOUNT;
    DELETE FROM RETAIL_BRONZE.WMS.STOCK_SNAPSHOT WHERE _BATCH_ID LIKE 'DRIP-%' AND ON_HAND < 0;
    stock_bronze := SQLROWCOUNT;
    DELETE FROM RETAIL_SILVER.STAGING.STG_WMS__STOCK_SNAPSHOTS WHERE ON_HAND < 0;
    stock_silver := SQLROWCOUNT;
    DELETE FROM RETAIL_SILVER.CONFORMED.FCT_INVENTORY_SNAPSHOTS WHERE STOCK_ON_HAND < 0;
    stock_conformed := SQLROWCOUNT;
    RETURN OBJECT_CONSTRUCT('planted_issues', 'all off',
        'removed', OBJECT_CONSTRUCT('bronze_pos_lines', pos_bronze, 'silver_pos_lines', pos_silver + pos_conformed,
                                    'bronze_stock_rows', stock_bronze, 'silver_stock_rows', stock_silver + stock_conformed),
        'next', 'EXECUTE TASK GRAPH PLATFORM.PIPELINE.DRIP_GRAPH RETRY LAST');
END;
$$;

DEFINE PROCEDURE PLATFORM.PIPELINE.GENERATE(MODE VARCHAR)
RETURNS VARIANT
LANGUAGE PYTHON
RUNTIME_VERSION = '3.11'
PACKAGES = ('snowflake-snowpark-python', 'numpy', 'pandas', 'pyarrow')
HANDLER = 'run'
COMMENT = 'BASELINE: rebuild all bronze history from the Baby Mart generators. NEXT_DAY: land the next business day (the drip).'
EXECUTE AS OWNER
AS
$$
import hashlib
import json
from datetime import date, datetime, timedelta, timezone

import numpy as np
import pandas as pd

BRONZE = "RETAIL_BRONZE"
HISTORY_START = date(2024, 7, 1)
HISTORY_END = date(2026, 5, 7)
NUM_ROWS = 500_000
STORE_COUNT = 60

# ---------------------------------------------------------------------------
# Reference data, as in retailer/data_generation/01_generate_dimensions.py
# ---------------------------------------------------------------------------
STORES = [
    ("S001", "Baby Mart Chadstone", "VIC", "Metro", "Melbourne", -37.886, 145.185, "Large Format"),
    ("S002", "Baby Mart Melbourne CBD", "VIC", "CBD", "Melbourne", -37.814, 144.963, "Standard"),
    ("S003", "Baby Mart South Yarra", "VIC", "Metro", "Melbourne", -37.838, 144.993, "Standard"),
    ("S004", "Baby Mart Geelong", "VIC", "Regional", "Geelong", -38.147, 144.361, "Standard"),
    ("S005", "Baby Mart Doncaster", "VIC", "Metro", "Melbourne", -37.784, 145.126, "Large Format"),
    ("S006", "Baby Mart Southland", "VIC", "Metro", "Melbourne", -37.959, 145.054, "Standard"),
    ("S007", "Baby Mart Fountain Gate", "VIC", "Metro", "Melbourne", -38.012, 145.295, "Standard"),
    ("S008", "Baby Mart Werribee", "VIC", "Metro", "Melbourne", -37.882, 144.662, "Standard"),
    ("S009", "Baby Mart Sydney CBD", "NSW", "CBD", "Sydney", -33.870, 151.208, "Standard"),
    ("S010", "Baby Mart Parramatta", "NSW", "Metro", "Sydney", -33.815, 151.001, "Large Format"),
    ("S011", "Baby Mart Bondi Junction", "NSW", "Metro", "Sydney", -33.893, 151.247, "Standard"),
    ("S012", "Baby Mart Castle Hill", "NSW", "Metro", "Sydney", -33.731, 150.998, "Standard"),
    ("S013", "Baby Mart Chatswood", "NSW", "Metro", "Sydney", -33.797, 151.181, "Standard"),
    ("S014", "Baby Mart Miranda", "NSW", "Metro", "Sydney", -34.039, 151.101, "Standard"),
    ("S015", "Baby Mart Newcastle", "NSW", "Regional", "Newcastle", -32.926, 151.776, "Standard"),
    ("S016", "Baby Mart Wollongong", "NSW", "Regional", "Wollongong", -34.424, 150.893, "Standard"),
    ("S017", "Baby Mart Brisbane CBD", "QLD", "CBD", "Brisbane", -27.470, 153.023, "Standard"),
    ("S018", "Baby Mart Chermside", "QLD", "Metro", "Brisbane", -27.385, 153.035, "Large Format"),
    ("S019", "Baby Mart Carindale", "QLD", "Metro", "Brisbane", -27.507, 153.102, "Standard"),
    ("S020", "Baby Mart Gold Coast", "QLD", "Regional", "Gold Coast", -28.017, 153.430, "Standard"),
    ("S021", "Baby Mart Toowoomba", "QLD", "Regional", "Toowoomba", -27.560, 151.954, "Standard"),
    ("S022", "Baby Mart Townsville", "QLD", "Regional", "Townsville", -19.258, 146.817, "Standard"),
    ("S023", "Baby Mart Adelaide CBD", "SA", "CBD", "Adelaide", -34.929, 138.601, "Standard"),
    ("S024", "Baby Mart Marion", "SA", "Metro", "Adelaide", -35.048, 138.556, "Large Format"),
    ("S025", "Baby Mart Tea Tree Plaza", "SA", "Metro", "Adelaide", -34.849, 138.698, "Standard"),
    ("S026", "Baby Mart Perth CBD", "WA", "CBD", "Perth", -31.951, 115.860, "Standard"),
    ("S027", "Baby Mart Karrinyup", "WA", "Metro", "Perth", -31.873, 115.778, "Large Format"),
    ("S028", "Baby Mart Joondalup", "WA", "Metro", "Perth", -31.748, 115.766, "Standard"),
    ("S029", "Baby Mart Cannington", "WA", "Metro", "Perth", -32.017, 115.935, "Standard"),
    ("S030", "Baby Mart Hobart", "TAS", "Metro", "Hobart", -42.880, 147.325, "Standard"),
    ("S031", "Baby Mart Launceston", "TAS", "Regional", "Launceston", -41.438, 147.135, "Standard"),
    ("S032", "Baby Mart Canberra", "ACT", "Metro", "Canberra", -35.282, 149.129, "Standard"),
    ("S033", "Baby Mart Belconnen", "ACT", "Metro", "Canberra", -35.239, 149.065, "Standard"),
    ("S034", "Baby Mart Darwin", "NT", "Metro", "Darwin", -12.462, 130.842, "Standard"),
    ("S035", "Baby Mart Ringwood", "VIC", "Metro", "Melbourne", -37.815, 145.229, "Standard"),
    ("S036", "Baby Mart Highpoint", "VIC", "Metro", "Melbourne", -37.773, 144.889, "Large Format"),
    ("S037", "Baby Mart Macquarie Centre", "NSW", "Metro", "Sydney", -33.774, 151.121, "Standard"),
    ("S038", "Baby Mart Hornsby", "NSW", "Metro", "Sydney", -33.703, 151.099, "Standard"),
    ("S039", "Baby Mart Indooroopilly", "QLD", "Metro", "Brisbane", -27.499, 152.975, "Standard"),
    ("S040", "Baby Mart Robina", "QLD", "Metro", "Gold Coast", -28.077, 153.385, "Standard"),
    ("S041", "Baby Mart Booragoon", "WA", "Metro", "Perth", -32.039, 115.837, "Standard"),
    ("S042", "Baby Mart Morley", "WA", "Metro", "Perth", -31.892, 115.903, "Standard"),
    ("S043", "Baby Mart Knox", "VIC", "Metro", "Melbourne", -37.862, 145.237, "Standard"),
    ("S044", "Baby Mart Frankston", "VIC", "Metro", "Melbourne", -38.143, 145.126, "Standard"),
    ("S045", "Baby Mart Liverpool", "NSW", "Metro", "Sydney", -33.921, 150.922, "Standard"),
    ("S046", "Baby Mart Penrith", "NSW", "Metro", "Sydney", -33.755, 150.687, "Standard"),
    ("S047", "Baby Mart Mt Gravatt", "QLD", "Metro", "Brisbane", -27.535, 153.079, "Standard"),
    ("S048", "Baby Mart Sunshine Coast", "QLD", "Regional", "Sunshine Coast", -26.680, 153.041, "Standard"),
    ("S049", "Baby Mart Elizabeth", "SA", "Metro", "Adelaide", -34.717, 138.670, "Standard"),
    ("S050", "Baby Mart Ballarat", "VIC", "Regional", "Ballarat", -37.562, 143.850, "Standard"),
    ("S051", "Baby Mart Bendigo", "VIC", "Regional", "Bendigo", -36.758, 144.279, "Standard"),
    ("S052", "Baby Mart Albury", "NSW", "Regional", "Albury", -36.081, 146.916, "Standard"),
    ("S053", "Baby Mart Cairns", "QLD", "Regional", "Cairns", -16.920, 145.771, "Standard"),
    ("S054", "Baby Mart Rockhampton", "QLD", "Regional", "Rockhampton", -23.381, 150.510, "Standard"),
    ("S055", "Baby Mart Mandurah", "WA", "Regional", "Mandurah", -32.524, 115.748, "Standard"),
    ("S056", "Baby Mart Epping", "VIC", "Metro", "Melbourne", -37.643, 145.014, "Standard"),
    ("S057", "Baby Mart Eastgardens", "NSW", "Metro", "Sydney", -33.943, 151.226, "Standard"),
    ("S058", "Baby Mart North Lakes", "QLD", "Metro", "Brisbane", -27.232, 153.002, "Standard"),
    ("S059", "Baby Mart Midland", "WA", "Metro", "Perth", -31.886, 116.012, "Standard"),
    ("S060", "Baby Mart Warringah", "NSW", "Metro", "Sydney", -33.768, 151.272, "Large Format"),
]

SUPPLIERS = [
    (1, "Bugaboo Australia", "SUP001", "James Wright", "james@bugaboo.com.au", "Net 30", 21),
    (2, "Uppababy ANZ", "SUP002", "Sarah Chen", "sarah@uppababy.com.au", "Net 30", 28),
    (3, "Silver Cross AU", "SUP003", "Michael Brown", "michael@silvercross.com.au", "Net 45", 35),
    (4, "Babyzen Pacific", "SUP004", "Lucy Kim", "lucy@babyzen.com.au", "Net 30", 42),
    (5, "Mountain Buggy", "SUP005", "Tom Wilson", "tom@mountainbuggy.co.nz", "Net 30", 14),
    (6, "Maxi-Cosi (Dorel)", "SUP006", "Emma Davis", "emma@dorel.com.au", "Net 30", 21),
    (7, "Britax Australia", "SUP007", "David Lee", "david@britax.com.au", "Net 30", 14),
    (8, "Cybex (Goodbaby)", "SUP008", "Anna Muller", "anna@cybex.com.au", "Net 45", 42),
    (9, "Nuna Baby", "SUP009", "Rachel Green", "rachel@nunababy.com.au", "Net 30", 35),
    (10, "Infasecure", "SUP010", "Mark Thompson", "mark@infasecure.com.au", "Net 14", 7),
    (11, "Kimberly-Clark (Huggies)", "SUP011", "Paul Anderson", "paul@kca.com.au", "Net 30", 7),
    (12, "P&G (Pampers)", "SUP012", "Nicole Wang", "nicole@pg.com.au", "Net 30", 7),
    (13, "Rascal + Friends", "SUP013", "Jack Morrison", "jack@rascalfriends.com.au", "Net 30", 14),
    (14, "Tooshies by TOM", "SUP014", "Hannah Scott", "hannah@tooshies.com.au", "Net 14", 7),
    (15, "ECO by Naty", "SUP015", "Erik Lindgren", "erik@naty.com", "Net 45", 56),
    (16, "Hanesbrands (Bonds Baby)", "SUP016", "Chris Martin", "chris@hanes.com.au", "Net 30", 14),
    (17, "Purebaby", "SUP017", "Miriam Katz", "miriam@purebaby.com.au", "Net 14", 7),
    (18, "Cotton On Group", "SUP018", "Tim Fletcher", "tim@cottonon.com.au", "Net 14", 7),
    (19, "Marquise", "SUP019", "Sophie Laurent", "sophie@marquise.com.au", "Net 30", 14),
    (20, "Bebe by Minihaha", "SUP020", "Grace Chen", "grace@minihaha.com.au", "Net 30", 14),
    (21, "Philips (Avent)", "SUP021", "Robert Hill", "robert@philips.com.au", "Net 30", 21),
    (22, "Mayborn (Tommee Tippee)", "SUP022", "Jessica Park", "jessica@mayborn.com.au", "Net 30", 21),
    (23, "Handi-Craft (Dr Browns)", "SUP023", "Andrew Kim", "andrew@handi-craft.com.au", "Net 45", 35),
    (24, "Pigeon Australia", "SUP024", "Yuki Tanaka", "yuki@pigeon.com.au", "Net 30", 28),
    (25, "NUK (Mapa)", "SUP025", "Stefan Weber", "stefan@nuk.com.au", "Net 45", 42),
]

BRANDS = [
    (1, "Bugaboo", 1, "Premium", "Netherlands"), (2, "Uppababy", 2, "Premium", "USA"),
    (3, "Silver Cross", 3, "Premium", "UK"), (4, "Babyzen", 4, "Premium", "France"),
    (5, "Mountain Buggy", 5, "Mid", "New Zealand"), (6, "Maxi-Cosi", 6, "Premium", "Netherlands"),
    (7, "Britax", 7, "Mid", "Germany"), (8, "Cybex", 8, "Premium", "Germany"),
    (9, "Nuna", 9, "Premium", "Netherlands"), (10, "Infasecure", 10, "Value", "Australia"),
    (11, "Huggies", 11, "Mid", "USA"), (12, "Pampers", 12, "Mid", "USA"),
    (13, "Rascal + Friends", 13, "Mid", "Australia"), (14, "Tooshies", 14, "Premium", "Australia"),
    (15, "ECO by Naty", 15, "Premium", "Sweden"), (16, "Bonds Baby", 16, "Mid", "Australia"),
    (17, "Purebaby", 17, "Premium", "Australia"), (18, "Cotton On Baby", 18, "Value", "Australia"),
    (19, "Marquise", 19, "Mid", "Australia"), (20, "Bebe", 20, "Premium", "Australia"),
    (21, "Avent", 21, "Mid", "UK"), (22, "Tommee Tippee", 22, "Mid", "UK"),
    (23, "Dr Browns", 23, "Mid", "USA"), (24, "Pigeon", 24, "Mid", "Japan"),
    (25, "NUK", 25, "Mid", "Germany"),
]

SEGMENTS = [
    (1, "First-time Parents", "New parents purchasing for their first child, high research, premium-leaning"),
    (2, "Second-time Parents", "Experienced parents, value-seeking, know what they want"),
    (3, "Gift Buyers", "Purchasing gifts for others, seasonal spikes, premium items"),
    (4, "Grandparents", "Big ticket purchases, infrequent but high AOV"),
    (5, "Expecting", "Registry-driven, discovery phase, building nursery"),
    (6, "Registry Shoppers", "Following someone else's list, diverse basket"),
]

CATEGORIES = [
    ("Prams & Strollers", [1, 2, 3, 4, 5], ["Single Stroller", "Double Stroller", "Travel System", "Capsule Stroller", "Accessories"], (299, 2499)),
    ("Car Seats", [6, 7, 8, 9, 10], ["Capsule (0-6m)", "Convertible (0-4y)", "Booster (4-8y)", "Harness Booster", "Accessories"], (149, 899)),
    ("Nappies & Wipes", [11, 12, 13, 14, 15], ["Newborn Nappies", "Crawler Nappies", "Toddler Nappies", "Pull-Ups", "Wipes"], (8, 45)),
    ("Clothing", [16, 17, 18, 19, 20], ["Bodysuits & Onesies", "Sleepwear", "Outerwear", "Accessories", "Footwear"], (12, 89)),
    ("Feeding", [21, 22, 23, 24, 25], ["Bottles", "Breast Pumps", "Sterilisers", "Highchairs", "Accessories"], (9, 399)),
]

# 02_generate_transactions.py
BRAND_GROWTH = {1: -0.08, 2: 0.24, 3: 0.03, 4: 0.06, 5: -0.02, 6: 0.07, 7: 0.03, 8: 0.15, 9: 0.05, 10: -0.13,
                11: 0.01, 12: -0.06, 13: 0.19, 14: 0.09, 15: 0.07, 16: 0.04, 17: 0.12, 18: 0.04, 19: 0.01, 20: -0.09,
                21: 0.05, 22: 0.03, 23: 0.12, 24: 0.02, 25: -0.07}
BRAND_WEIGHT = {1: 3.0, 2: 2.5, 3: 1.5, 4: 1.2, 5: 1.0, 6: 2.0, 7: 2.5, 8: 1.5, 9: 1.2, 10: 1.8,
                11: 5.0, 12: 3.0, 13: 4.0, 14: 1.5, 15: 1.0, 16: 3.0, 17: 2.0, 18: 3.5, 19: 1.5, 20: 1.0,
                21: 2.5, 22: 2.0, 23: 1.5, 24: 1.2, 25: 0.8}
COMPETITORS = ["Coles", "Woolworths", "Amazon AU", "Chemist Warehouse"]

# Supplier delivery performance (DIFOT %) by brand, as in retailer/sql/05_create_agent.sql
BASE_DIFOT = {"Huggies": 94.2, "Bugaboo": 87.1, "Uppababy": 91.8, "Rascal + Friends": 96.4, "Maxi-Cosi": 92.6,
              "Pampers": 93.8, "Cybex": 90.4, "Bonds Baby": 97.1, "Dr Browns": 95.2, "Infasecure": 82.3,
              "Silver Cross": 88.6, "Babyzen": 89.2, "Mountain Buggy": 86.4, "Purebaby": 94.8, "Tooshies": 95.6,
              "ECO by Naty": 91.2, "Cotton On Baby": 96.8, "Marquise": 93.4, "Bebe": 84.2, "Britax": 93.1,
              "Nuna": 90.8, "Avent": 95.4, "Tommee Tippee": 94.6, "Pigeon": 92.8, "NUK": 88.4}
DCS = ["DC-SYD", "DC-MEL", "DC-BNE"]

FIRST_NAMES = ["Olivia", "Charlotte", "Amelia", "Isla", "Mia", "Ava", "Grace", "Willow", "Harper", "Chloe",
               "Emily", "Sophie", "Ruby", "Zoe", "Lily", "Ella", "Matilda", "Evie", "Hannah", "Sarah",
               "Oliver", "Noah", "Jack", "William", "Leo", "Lucas", "Thomas", "Henry", "Charlie", "James",
               "Liam", "Ethan", "Hudson", "Samuel", "Daniel", "Joshua", "Max", "Archie", "Harrison", "Ryan"]
LAST_NAMES = ["Smith", "Jones", "Williams", "Brown", "Wilson", "Taylor", "Johnson", "White", "Martin", "Anderson",
              "Thompson", "Nguyen", "Thomas", "Walker", "Harris", "Lee", "Ryan", "Robinson", "Kelly", "King",
              "Davis", "Wright", "Evans", "Roberts", "Green", "Hall", "Wood", "Jackson", "Clarke", "Patel",
              "Khan", "Lewis", "James", "Phillips", "Mitchell", "Turner", "Young", "Campbell", "Scott", "Chen"]
POSTCODES = {"NSW": (2000, 2999), "VIC": (3000, 3999), "QLD": (4000, 4999), "SA": (5000, 5799),
             "WA": (6000, 6799), "TAS": (7000, 7799), "ACT": (2600, 2618), "NT": (800, 899)}


def h(*parts):
    """Deterministic 0..1 draw from a key, independent of the numpy streams."""
    digest = hashlib.md5("|".join(str(p) for p in parts).encode()).hexdigest()
    return int(digest[:12], 16) / float(16 ** 12)


def date_key(d):
    return int(d.strftime("%Y%m%d"))


def as_date(v):
    return None if v is None or pd.isna(v) else pd.Timestamp(v).date()


def task_run_id(session):
    """The task graph run this call belongs to, or None when called by hand."""
    try:
        return session.sql("SELECT SYSTEM$TASK_RUNTIME_INFO('CURRENT_TASK_GRAPH_RUN_GROUP_ID')").collect()[0][0]
    except Exception:
        return None


# ---------------------------------------------------------------------------
# The original generators, draw for draw
# ---------------------------------------------------------------------------
def gen_products():
    np.random.seed(42)
    rows, pk = [], 1
    for category, brands, classes, (lo, hi) in CATEGORIES:
        for bk in brands:
            brand = BRANDS[bk - 1]
            for cls in classes:
                n = np.random.randint(8, 20)
                for i in range(n):
                    retail = round(np.random.uniform(lo, hi), 2)
                    margin = round(np.random.uniform(0.25, 0.55), 2)
                    cost = round(retail * (1 - margin), 2)
                    season = np.random.choice(["SS25", "AW25", "SS26", "AW26", "Continuity"])
                    lifecycle = np.random.choice(["New", "Core", "Core", "Core", "Markdown", "Exit"])
                    rows.append(dict(product_key=pk, sku=f"SKU{pk:05d}", name=f"{brand[1]} {cls} {i + 1}",
                                     brand_key=bk, brand_name=brand[1], supplier_key=brand[2], category=category,
                                     cls=cls, subclass=f"{cls} Type {chr(65 + i % 3)}", unit_cost=cost,
                                     unit_retail=retail, margin_pct=margin, season=str(season),
                                     lifecycle=str(lifecycle)))
                    pk += 1
    return pd.DataFrame(rows)


def gen_customers(n=150000):
    np.random.seed(43)
    seg_p = [0.35, 0.25, 0.15, 0.10, 0.10, 0.05]
    states = ["VIC", "NSW", "QLD", "SA", "WA", "TAS", "ACT", "NT"]
    state_p = [0.26, 0.32, 0.20, 0.07, 0.10, 0.02, 0.02, 0.01]
    rows = []
    for i in range(n):
        seg = np.random.choice([1, 2, 3, 4, 5, 6], p=seg_p)
        first = HISTORY_START + timedelta(days=int(np.random.randint(0, 700)))
        state = np.random.choice(states, p=state_p)
        age = np.random.choice(["18-24", "25-34", "35-44", "45-54", "55+"])
        gender = np.random.choice(["F", "M", "Other"], p=[0.7, 0.25, 0.05])
        tier = np.random.choice(["Bronze", "Silver", "Gold", "Platinum"], p=[0.50, 0.30, 0.15, 0.05])
        spend = round(np.random.lognormal(6.5, 1.0), 2)
        txns = np.random.randint(1, 30)
        last = date(2026, 4, 1) + timedelta(days=int(np.random.randint(0, 37)))
        rows.append((i + 1, int(seg), first, str(state), str(age), str(gender), str(tier), spend, int(txns), last))
    return pd.DataFrame(rows, columns=["customer_key", "segment_key", "first_purchase", "state", "age_band",
                                       "gender", "tier", "lifetime_spend", "total_transactions", "last_purchase"])


def gen_promotions():
    np.random.seed(44)
    mechanics = ["% Off", "% Off", "Multi-buy", "Bundle", "GWP", "BOGO"]
    rows = []
    for i in range(500):
        mech = np.random.choice(mechanics)
        disc = {"% Off": np.random.choice([10, 15, 20, 25, 30]), "Multi-buy": 33, "Bundle": 15, "GWP": 0, "BOGO": 50}
        start = HISTORY_START + timedelta(days=int(np.random.randint(0, 700)))
        duration = int(np.random.choice([7, 14, 21]))
        channel = np.random.choice(["All", "All", "Online", "Instore"])
        rows.append((f"PRM{i + 1:04d}", f"Promo {i + 1} - {mech}", str(mech), float(disc[str(mech)]),
                     start, start + timedelta(days=duration), str(channel)))
    return pd.DataFrame(rows, columns=["PROMO_CODE", "PROMOTION_NAME", "MECHANIC", "DISCOUNT_PCT",
                                       "START_DATE", "END_DATE", "CHANNEL"])


def gen_transactions(products):
    np.random.seed(45)
    days = pd.date_range(HISTORY_START, HISTORY_END)
    total_days = len(days)
    dkeys = np.array([d.date() for d in days])
    weights = np.array([BRAND_WEIGHT.get(b, 1.0) for b in products["brand_key"]])
    weights = weights / weights.sum()
    idx = np.random.choice(len(products), size=NUM_ROWS, p=weights)
    brand_keys = products["brand_key"].values[idx]
    retail = products["unit_retail"].values[idx]
    pkeys = products["product_key"].values[idx]
    growth = np.array([BRAND_GROWTH.get(b, 0.0) for b in brand_keys])
    day_idx = np.random.randint(0, total_days, size=NUM_ROWS)
    bias = 1.0 + growth * (day_idx / total_days)
    keep = np.random.random(NUM_ROWS) < np.clip(bias, 0.3, 1.7)
    kept = np.where(keep)[0][:NUM_ROWS]
    if len(kept) < NUM_ROWS:
        extra = np.random.choice(np.where(keep)[0], size=NUM_ROWS - len(kept), replace=True)
        kept = np.concatenate([kept, extra])
    kept = kept[:NUM_ROWS]
    day_idx, pkeys, retail = day_idx[kept], pkeys[kept], retail[kept]
    store = np.random.randint(1, 61, size=NUM_ROWS)
    qty = np.random.choice([1, 1, 1, 2, 2, 3], size=NUM_ROWS)
    has_cust = np.random.random(NUM_ROWS) < 0.65
    cust = np.where(has_cust, np.random.randint(1, 150001, size=NUM_ROWS), 0)
    has_promo = np.random.random(NUM_ROWS) < 0.15
    promo = np.where(has_promo, np.random.randint(1, 501, size=NUM_ROWS), 0)
    discount_each = np.where(has_promo, retail * 0.2, 0.0)
    return pd.DataFrame({
        "seq": np.arange(1, NUM_ROWS + 1), "business_date": dkeys[day_idx], "store_key": store,
        "product_key": pkeys, "customer_key": cust, "promotion_key": promo, "qty": qty,
        "unit_price": np.round(retail, 2), "discount": np.round(discount_each * qty, 2),
        "net": np.round((retail - discount_each) * qty, 2)})


def gen_inventory(products):
    np.random.seed(46)
    pkeys = products["product_key"].tolist()
    rows = []
    for d in pd.date_range(date(2026, 4, 1), HISTORY_END).date:
        sampled = np.random.choice(pkeys, size=min(500, len(pkeys)), replace=False)
        for store in range(1, STORE_COUNT + 1):
            for pk in sampled:
                soh = max(0, int(np.random.lognormal(2.5, 1.2)))
                soo = np.random.randint(0, 20) if soh < 5 else 0
                rec = np.random.randint(0, 10) if np.random.random() < 0.3 else 0
                dsls = np.random.randint(0, 14)
                rows.append((d, store, int(pk), soh, int(soo), int(rec), int(dsls)))
    return pd.DataFrame(rows, columns=["snapshot_date", "store_key", "product_key", "on_hand", "on_order",
                                       "received", "days_since_last_sale"])


def gen_competitor_prices(products):
    np.random.seed(47)
    elig = products[products["category"].isin(["Nappies & Wipes", "Feeding"])].reset_index(drop=True)
    rows = []
    for week in pd.date_range(HISTORY_START, HISTORY_END, freq="W-MON").date:
        picked = np.random.choice(len(elig), size=min(50, len(elig)), replace=False)
        for i in picked:
            p = elig.iloc[int(i)]
            for comp in COMPETITORS:
                gap = np.random.uniform(-0.15, 0.05)
                rows.append((week, p["sku"], comp, round(p["unit_retail"] * (1 + gap), 2), round(p["unit_retail"], 2)))
    return rows


# ---------------------------------------------------------------------------
# New for the platform: purchase orders (DIFOT is computed from receipts) and
# customer feedback, both following the Baby Mart storylines.
# ---------------------------------------------------------------------------
def po_lines_for_week(rng, week, products, as_of):
    out = []
    for bk, brand, sk, _tier, _origin in BRANDS:
        sup = SUPPLIERS[sk - 1]
        lead = sup[6]
        skus = products.loc[products["brand_key"] == bk, ["sku", "unit_cost"]].values
        n = int(rng.randint(20, 61))
        for i in range(n):
            sku, cost = skus[int(rng.randint(0, len(skus)))]
            order_qty = int(rng.choice([24, 48, 72, 96, 120, 144]))
            expected = week + timedelta(days=lead)
            p = min(0.995, max(0.5, BASE_DIFOT[brand] / 100 + rng.uniform(-0.03, 0.03)))
            difot = rng.random_sample() < p
            mode = rng.random_sample()
            if difot:
                actual, received = expected - timedelta(days=int(rng.randint(0, 2))), order_qty
            elif mode < 0.60:
                actual, received = expected + timedelta(days=int(rng.randint(1, 6))), order_qty
            elif mode < 0.85:
                actual, received = expected, order_qty - int(rng.randint(1, max(2, order_qty // 4)))
            else:
                actual = expected + timedelta(days=int(rng.randint(1, 6)))
                received = order_qty - int(rng.randint(1, max(2, order_qty // 4)))
            dc = DCS[int(rng.randint(0, 3))]
            po = f"PO-{week:%Y%m%d}-{bk:02d}-{i + 1:03d}"
            if expected > as_of:
                out.append((po, 1, sup[2], sku, dc, week, expected, None, order_qty, None, float(cost), "OPEN"))
            else:
                out.append((po, 1, sup[2], sku, dc, week, expected, actual, order_qty, received, float(cost), "DELIVERED"))
    return out


PHRASES = {
    # (theme, polarity) -> phrases; {brand} {store} {cls} are filled from the purchase.
    ("Staff and expert advice", "POS"): [
        "The team at {store} took the time to explain every option. Great advice.",
        "Staff were patient and really knew the {cls} range.",
        "Lovely staff member helped us compare three {cls} options without any pressure."],
    ("Product quality and safety", "POS"): [
        "The {brand} {cls} is excellent quality and easy to use.",
        "Really happy with our {brand} purchase, solid and well made.",
        "Safety features on the {brand} were explained clearly and it feels sturdy."],
    ("Range and choice", "POS"): [
        "Great range, found exactly the {cls} we wanted.",
        "Lots of choice across brands and easy to compare side by side."],
    ("Store experience", "POS"): [
        "Clean, bright store and easy parking.",
        "Lovely shopping experience at {store}, will be back."],
    ("Price and value", "POS"): [
        "Good value compared to other stores.",
        "Price match was quick and painless."],
    ("Delivery and click and collect", "POS"): [
        "Click and collect was ready within the hour.",
        "Delivery arrived a day earlier than promised."],
    ("Promotions and offers", "POS"): [
        "The member deal saved us a lot.",
        "Great promotion on {brand}, we stocked up."],
    ("Range and choice", "NEU"): ["Found what we needed.", "Range was fine, nothing special."],
    ("Store experience", "NEU"): ["Store was busy but okay.", "An average visit."],
    ("Product quality and safety", "NEU"): ["The {brand} {cls} does the job."],
    ("Product quality and safety", "MIXED"): [
        "Love the {brand} {cls} but the instructions could be clearer.",
        "Good product, though it took a while to work out the fold."],
    ("Store experience", "MIXED"): ["Helpful staff but a long queue at the checkout."],
    ("Out of stock", "NEG"): [
        "The {cls} I wanted was out of stock at {store}.",
        "Shelves were half empty in the {cls} aisle."],
    ("Price and value", "NEG"): [
        "Prices have gone up a lot lately.",
        "Found the same item cheaper elsewhere."],
    ("Store experience", "NEG"): [
        "Messy store and nobody around to help.",
        "Checkout queue took twenty minutes."],
    ("Product quality and safety", "NEG"): [
        "The {brand} {cls} broke within a month.",
        "Disappointed with the quality of the {brand} {cls}."],
    ("Staff and expert advice", "NEG"): ["Staff did not know much about the {cls} range."],
    ("Delivery and click and collect", "NEG"): [
        "Click and collect order was not ready when I arrived.",
        "Delivery was late and nobody told us why."],
    ("Returns and refunds", "NEG"): ["The return took three visits to sort out."],
    ("Promotions and offers", "NEG"): ["The advertised promotion did not scan at the register."],
    ("App and website", "NEG"): ["The app logged me out at checkout."],
}
STORY_PHRASES = {
    "RF_SHORT": ("Out of stock", "NEG", [
        "Got the email about the Rascal + Friends crawler nappies deal, drove to {store} and the shelf was empty.",
        "Second week in a row {store} has had no Rascal + Friends crawler nappies. Why advertise what you do not have?",
        "The Rascal + Friends nappies on special were sold out online and at {store}, so I bought another brand elsewhere.",
        "Empty shelves again at {store} for Rascal + Friends. We go through a pack every few days."]),
    "BUGABOO_QUALITY": ("Product quality and safety", "NEG", [
        "The {brand} wheel started squeaking after two weeks.",
        "Fold mechanism on our {brand} jammed twice already.",
        "For the price of a {brand} I expected the frame to feel less wobbly."]),
    "FITTING": ("Staff and expert advice", "POS", [
        "Free car seat fitting at {store} was brilliant, the staff member was so thorough.",
        "They fitted our {brand} seat in the car park and showed us how to adjust the harness.",
        "The car seat fitting service is the reason we shop at Baby Mart."]),
    "WA_DELIVERY": ("Delivery and click and collect", "NEG", [
        "Delivery to Perth took over a week with no updates.",
        "Our order to WA was delayed twice. Very frustrating."]),
    "APP_OUTAGE": ("App and website", "NEG", [
        "The website kept crashing at checkout.",
        "App would not load my member card all week."]),
    "GOLD_PRICE": ("Price and value", "NEG", [
        "As a Gold member I expected better prices. Woolworths was cheaper on nappies.",
        "My member discount barely covers the price rises this year."]),
}
BASE_THEMES = {
    "POS": [("Staff and expert advice", 0.28), ("Product quality and safety", 0.24), ("Range and choice", 0.16),
            ("Store experience", 0.14), ("Price and value", 0.08), ("Delivery and click and collect", 0.05),
            ("Promotions and offers", 0.05)],
    "NEU": [("Range and choice", 0.6), ("Store experience", 0.25), ("Product quality and safety", 0.15)],
    "MIXED": [("Product quality and safety", 0.6), ("Store experience", 0.4)],
    "NEG": [("Out of stock", 0.18), ("Price and value", 0.18), ("Store experience", 0.16),
            ("Product quality and safety", 0.14), ("Staff and expert advice", 0.10),
            ("Delivery and click and collect", 0.08), ("Returns and refunds", 0.07),
            ("Promotions and offers", 0.06), ("App and website", 0.03)],
}


def pick_theme(polarity, u):
    acc = 0.0
    for theme, w in BASE_THEMES[polarity]:
        acc += w
        if u < acc:
            return theme
    return BASE_THEMES[polarity][-1][0]


def storyline(row, u_story):
    d, state, cat, cls, brand, tier = row
    if cat == "Nappies & Wipes" and brand != "Rascal + Friends" and state == "NSW" and d >= date(2026, 4, 20) \
            and u_story < (0.75 if d >= date(2026, 4, 28) else 0.35):
        return "RF_SHORT"
    if brand == "Bugaboo" and u_story < 0.28:
        return "BUGABOO_QUALITY"
    if tier in ("Gold", "Platinum") and date(2026, 2, 1) <= d <= date(2026, 4, 30) and u_story < 0.10:
        return "GOLD_PRICE"
    if cls in ("Capsule (0-6m)", "Convertible (0-4y)") and u_story < 0.40:
        return "FITTING"
    if state == "WA" and date(2026, 3, 1) <= d <= date(2026, 4, 30) and u_story < 0.25:
        return "WA_DELIVERY"
    if date(2026, 3, 9) <= d <= date(2026, 3, 15) and u_story < 0.30:
        return "APP_OUTAGE"
    return None


def feedback_rows(lines, as_of):
    """lines: member POS lines with business_date, store_code, suburb, state, sku, brand_name, category, cls,
    member_id, tier, txn_id. Surveys and reviews hang off real purchases; care emails a few days later."""
    out = []
    for r in lines.itertuples(index=False):
        key = r.txn_id
        u = h(key, "pick")
        nsw_window = r.category == "Nappies & Wipes" and r.state == "NSW" and r.business_date >= date(2026, 4, 20)
        if nsw_window and u < 0.22:
            channel = "SURVEY"
        elif u < 0.050:
            channel = "SURVEY"
        elif u < 0.050 + (0.030 if r.category in ("Car Seats", "Prams & Strollers", "Feeding") else 0.010):
            channel = "REVIEW"
        elif (0.88 if nsw_window else 0.990) <= u < 0.996:
            channel = "CARE"
        else:
            continue
        story = storyline((r.business_date, r.state, r.category, r.cls, r.brand_name, r.tier), h(key, "story"))
        if story in ("WA_DELIVERY", "APP_OUTAGE") and channel == "REVIEW":
            story = None
        if story:
            theme, polarity, phrases = STORY_PHRASES[story]
        else:
            up = h(key, "pol")
            polarity = "POS" if up < 0.56 else "NEU" if up < 0.74 else "MIXED" if up < 0.80 else "NEG"
            theme = pick_theme(polarity, h(key, "theme"))
            phrases = PHRASES.get((theme, polarity)) or PHRASES[("Store experience", polarity)]
        text = phrases[int(h(key, "phrase") * len(phrases))].format(
            brand=r.brand_name, store=r.suburb, cls=r.cls.lower())
        submitted = datetime.combine(r.business_date, datetime.min.time()) + timedelta(hours=8 + int(h(key, "hr") * 12))
        if channel == "CARE":
            submitted += timedelta(days=1 + int(h(key, "lag") * 9))
            if submitted.date() > as_of:
                continue
        nps = star = None
        if channel == "SURVEY":
            un = h(key, "nps")
            nps = {"POS": 9 + int(un * 2), "NEU": 7 + int(un * 2), "MIXED": 6 + int(un * 3)}.get(polarity, int(un * 7))
            if story is None and ((polarity == "NEU" and h(key, "txt") < 0.55) or (polarity == "POS" and h(key, "txt") < 0.30)):
                text = None
        if channel == "REVIEW":
            us = h(key, "star")
            star = {"POS": 4 if us < 0.2 else 5, "NEU": 3 + int(us * 2), "MIXED": 3}.get(polarity, 1 + int(us * 2))
        prefix = {"SURVEY": "SRV", "REVIEW": "REV", "CARE": "CARE"}[channel]
        out.append((f"{prefix}-{key}", channel, submitted, r.member_id, r.store_code, r.sku, None, nps, star, text))
    return out


def social_rows(days, as_of):
    out = []
    for d in days:
        for code, name, state, *_rest in STORES:
            u = h(code, d, "soc_pick")
            rf = state == "NSW" and d >= date(2026, 4, 28)
            if not (u < (0.65 if rf else 0.07) or (state == "WA" and date(2026, 3, 1) <= d <= date(2026, 4, 30) and u < 0.20)
                    or (date(2026, 3, 9) <= d <= date(2026, 3, 15) and u < 0.25)):
                continue
            us = h(code, d, "soc_story")
            story = ("RF_SHORT" if rf and us < 0.70 else
                     "WA_DELIVERY" if state == "WA" and date(2026, 3, 1) <= d <= date(2026, 4, 30) and us < 0.30 else
                     "APP_OUTAGE" if date(2026, 3, 9) <= d <= date(2026, 3, 15) and us < 0.40 else
                     "FITTING" if us > 0.93 else None)
            if story:
                _theme, _pol, phrases = STORY_PHRASES[story]
                phrases = [p for p in phrases if "{brand}" not in p] or phrases
            else:
                up = h(code, d, "soc_pol")
                pol = "POS" if up < 0.50 else "NEU" if up < 0.62 else "MIXED" if up < 0.68 else "NEG"
                theme = pick_theme(pol, h(code, d, "soc_theme"))
                phrases = [p for p in (PHRASES.get((theme, pol)) or PHRASES[("Store experience", pol)])
                           if "{brand}" not in p and "{cls}" not in p] or PHRASES[("Store experience", pol)]
            text = phrases[int(h(code, d, "soc_text") * len(phrases))].format(
                store=name.replace("Baby Mart ", ""), brand="Rascal + Friends", cls="nappies")
            platform = ["Instagram", "Facebook", "TikTok", "Google Reviews"][int(h(code, d, "plat") * 4)]
            star = None
            if platform == "Google Reviews":
                star = 5 if "great" in text.lower() or "brilliant" in text.lower() or "lovely" in text.lower() else 2
            ts = datetime.combine(d, datetime.min.time()) + timedelta(hours=7 + int(h(code, d, "hr") * 15))
            out.append((f"SOC-{code}-{d:%Y%m%d}", "SOCIAL", ts, None, code, None, platform, None, star, text))
    return out


def member_pii(customers):
    """Synthetic personal data for loyalty members, from a hash of the member id."""
    ids = customers["customer_key"].values
    first, last, email, mobile, postcode, opt_in = [], [], [], [], [], []
    for ck, state in zip(ids, customers["state"].values):
        mid = f"CUST{ck:06d}"
        f = FIRST_NAMES[int(h(mid, "fn") * len(FIRST_NAMES))]
        l = LAST_NAMES[int(h(mid, "ln") * len(LAST_NAMES))]
        e = f"{f}.{l}{ck}@{['example.com', 'example.net', 'example.org'][int(h(mid, 'dom') * 3)]}".lower()
        if h(mid, "bad_email") < 0.002:          # a few malformed addresses, as real CRMs have
            e = e.replace("@", " at ")
        lo, hi = POSTCODES[state]
        first.append(f); last.append(l); email.append(e)
        mobile.append("04" + str(int(h(mid, "mob") * 1e8)).zfill(8))
        postcode.append(str(lo + int(h(mid, "pc") * (hi - lo + 1))).zfill(4))
        opt_in.append(h(mid, "opt") < 0.7)
    return first, last, email, mobile, postcode, opt_in


# ---------------------------------------------------------------------------
# Loading
# ---------------------------------------------------------------------------
def now_utc():
    return pd.Timestamp(datetime.now(timezone.utc))


def load(session, df, schema, table, batch, source_file, truncate=False):
    df = df.copy()
    df["_BATCH_ID"] = batch
    df["_SOURCE_FILE"] = source_file
    df["_LOADED_AT"] = now_utc()
    if truncate:
        session.sql(f"TRUNCATE TABLE {BRONZE}.{schema}.{table}").collect()
    if len(df):
        session.write_pandas(df, table, database=BRONZE, schema=schema, auto_create_table=False,
                             overwrite=False, quote_identifiers=True, use_logical_type=True)
    return len(df)


def load_json(session, docs, schema, table, column, batch, source_file, truncate=False):
    """VARIANT columns: stage the documents as text, then PARSE_JSON them in."""
    tmp = f"_GEN_{table}_STAGE"
    pdf = pd.DataFrame({"DOC": [json.dumps(d) for d in docs]})
    session.write_pandas(pdf, tmp, database=BRONZE, schema=schema, auto_create_table=True,
                         table_type="temporary", overwrite=True, quote_identifiers=True)
    if truncate:
        session.sql(f"TRUNCATE TABLE {BRONZE}.{schema}.{table}").collect()
    session.sql(f"""INSERT INTO {BRONZE}.{schema}.{table} ({column}, _BATCH_ID, _SOURCE_FILE, _LOADED_AT)
                    SELECT PARSE_JSON("DOC"), '{batch}', '{source_file}', CURRENT_TIMESTAMP()
                    FROM {BRONZE}.{schema}."{tmp}" """).collect()
    session.sql(f'DROP TABLE IF EXISTS {BRONZE}.{schema}."{tmp}"').collect()
    return len(docs)


def product_docs(products, published):
    docs = []
    for p in products.itertuples(index=False):
        docs.append({"sku": p.sku, "name": p.name, "brand": p.brand_name, "brand_code": f"BR{p.brand_key:02d}",
                     "supplier_code": SUPPLIERS[p.supplier_key - 1][2],
                     "hierarchy": {"category": p.category, "class": p.cls, "subclass": p.subclass},
                     "pricing": {"cost": p.unit_cost, "retail": p.unit_retail, "currency": "AUD"},
                     "season": p.season, "lifecycle": p.lifecycle, "published_at": published})
    return docs


def pos_frame(tx, products, stores_df, ts_rng, start_seq=None, txn_prefix=None):
    sku = products.set_index("product_key")["sku"]
    store_codes = np.array([s[0] for s in STORES])
    if txn_prefix is None:
        txn_ids = [f"TXN{i:08d}" for i in tx["seq"]]
    else:
        txn_ids = [f"{txn_prefix}{i:05d}" for i in tx["seq"]]
    hours = ts_rng.randint(8, 21, size=len(tx))
    minutes = ts_rng.randint(0, 60, size=len(tx))
    ts = [datetime.combine(d, datetime.min.time()) + timedelta(hours=int(hh), minutes=int(mm))
          for d, hh, mm in zip(tx["business_date"], hours, minutes)]
    tender = np.array(["CARD", "CARD", "CARD", "EFTPOS", "CASH", "APPLE_PAY"])[ts_rng.randint(0, 6, size=len(tx))]
    return pd.DataFrame({
        "TXN_ID": txn_ids, "LINE_NO": 1, "BUSINESS_DATE": tx["business_date"].values, "TXN_TS": ts,
        "STORE_CODE": store_codes[tx["store_key"].values - 1], "REGISTER_NO": ts_rng.randint(1, 7, size=len(tx)),
        "SKU": sku.loc[tx["product_key"].values].values,
        "MEMBER_ID": [f"CUST{c:06d}" if c else None for c in tx["customer_key"]],
        "PROMO_CODE": [p if isinstance(p, str) else (f"PRM{p:04d}" if p else None) for p in tx["promotion_key"]],
        "QTY": tx["qty"].values, "UNIT_PRICE": tx["unit_price"].values, "DISCOUNT_AMT": tx["discount"].values,
        "NET_AMOUNT": tx["net"].values, "TENDER_TYPE": tender})


def feedback_frame(rows):
    return pd.DataFrame(rows, columns=["FEEDBACK_ID", "CHANNEL", "SUBMITTED_AT", "MEMBER_ID", "STORE_CODE", "SKU",
                                       "PLATFORM", "NPS_SCORE", "STAR_RATING", "FEEDBACK_TEXT"])


def member_lines(pos, products, tiers):
    p = products.set_index("sku")
    m = pos[pos["MEMBER_ID"].notna() & pos["SKU"].notna()].copy()
    m = m[m["SKU"].isin(p.index)]
    store = {s[0]: s for s in STORES}
    return pd.DataFrame({
        "txn_id": m["TXN_ID"].values, "business_date": m["BUSINESS_DATE"].values,
        "store_code": m["STORE_CODE"].values,
        "suburb": [store[c][1].replace("Baby Mart ", "") if c in store else c for c in m["STORE_CODE"]],
        "state": [store[c][2] if c in store else None for c in m["STORE_CODE"]],
        "sku": m["SKU"].values, "brand_name": p.loc[m["SKU"], "brand_name"].values,
        "category": p.loc[m["SKU"], "category"].values, "cls": p.loc[m["SKU"], "cls"].values,
        "member_id": m["MEMBER_ID"].values, "tier": [tiers.get(x) for x in m["MEMBER_ID"]]})


# ---------------------------------------------------------------------------
# Modes
# ---------------------------------------------------------------------------
def baseline(session):
    batch = "BASELINE"
    counts = {}
    products = gen_products()
    customers = gen_customers()
    promotions = gen_promotions()
    tx = gen_transactions(products)
    inventory = gen_inventory(products)
    prices = gen_competitor_prices(products)

    stores = pd.DataFrame([(s[0], s[1], s[2], s[3], s[4], s[5], s[6], s[7], date(2020, 1, 1), "OPEN") for s in STORES],
                          columns=["STORE_CODE", "STORE_NAME", "STATE", "REGION", "CITY", "LATITUDE", "LONGITUDE",
                                   "STORE_FORMAT", "OPEN_DATE", "STATUS"])
    counts["ERP.STORE_MASTER"] = load(session, stores, "ERP", "STORE_MASTER", batch, "erp/store_master.csv", True)
    sup = pd.DataFrame([(s[2], s[1], s[3], s[4], s[5], s[6]) for s in SUPPLIERS],
                       columns=["SUPPLIER_CODE", "SUPPLIER_NAME", "CONTACT_NAME", "CONTACT_EMAIL", "PAYMENT_TERMS",
                                "LEAD_TIME_DAYS"])
    counts["ERP.SUPPLIER_MASTER"] = load(session, sup, "ERP", "SUPPLIER_MASTER", batch, "erp/supplier_master.csv", True)
    counts["ERP.PROMOTION"] = load(session, promotions, "ERP", "PROMOTION", batch, "erp/promotions.csv", True)
    brands = pd.DataFrame([(f"BR{b[0]:02d}", b[1], SUPPLIERS[b[2] - 1][2], b[3], b[4]) for b in BRANDS],
                          columns=["BRAND_CODE", "BRAND_NAME", "SUPPLIER_CODE", "PRICE_TIER", "BRAND_ORIGIN"])
    counts["PIM.BRAND"] = load(session, brands, "PIM", "BRAND", batch, "pim/brands.csv", True)
    counts["PIM.PRODUCT_FEED"] = load_json(session, product_docs(products, "2024-06-30T20:00:00+10:00"),
                                           "PIM", "PRODUCT_FEED", "RECORD", batch, "pim/product_feed_full.json", True)
    seg = pd.DataFrame(SEGMENTS, columns=["SEGMENT_CODE", "SEGMENT_NAME", "SEGMENT_DESCRIPTION"])
    counts["CRM.SEGMENT"] = load(session, seg, "CRM", "SEGMENT", batch, "crm/segments.csv", True)

    first, last, email, mobile, postcode, opt_in = member_pii(customers)
    members = pd.DataFrame({
        "MEMBER_ID": [f"CUST{c:06d}" for c in customers["customer_key"]], "SEGMENT_CODE": customers["segment_key"],
        "FIRST_NAME": first, "LAST_NAME": last, "EMAIL": email, "MOBILE": mobile, "POSTCODE": postcode,
        "STATE": customers["state"], "AGE_BAND": customers["age_band"], "GENDER": customers["gender"],
        "LOYALTY_TIER": customers["tier"], "JOINED_DATE": customers["first_purchase"],
        "LAST_PURCHASE_DATE": customers["last_purchase"], "LIFETIME_SPEND": customers["lifetime_spend"],
        "TOTAL_TRANSACTIONS": customers["total_transactions"], "EMAIL_OPT_IN": opt_in})
    counts["CRM.LOYALTY_MEMBER"] = load(session, members, "CRM", "LOYALTY_MEMBER", batch, "crm/members_full.csv", True)

    pos = pos_frame(tx, products, stores, np.random.RandomState(50))
    counts["POS.SALES_LINE"] = load(session, pos, "POS", "SALES_LINE", batch, "pos/sales_lines_history.csv", True)

    sku = products.set_index("product_key")["sku"]
    store_codes = np.array([s[0] for s in STORES])
    wms = pd.DataFrame({"SNAPSHOT_DATE": inventory["snapshot_date"].values,
                        "STORE_CODE": store_codes[inventory["store_key"].values - 1],
                        "SKU": sku.loc[inventory["product_key"].values].values,
                        "ON_HAND": inventory["on_hand"].values, "ON_ORDER": inventory["on_order"].values,
                        "RECEIVED_QTY": inventory["received"].values,
                        "DAYS_SINCE_LAST_SALE": inventory["days_since_last_sale"].values})
    counts["WMS.STOCK_SNAPSHOT"] = load(session, wms, "WMS", "STOCK_SNAPSHOT", batch, "wms/stock_snapshots_history.csv", True)

    docs = [{"retailer": c, "sku": s, "shelf_price": cp, "our_price": op, "observed_at": f"{w.isoformat()}T06:00:00+10:00"}
            for (w, s, c, cp, op) in prices]
    counts["MARKET.PRICE_SCRAPE"] = load_json(session, docs, "MARKET", "PRICE_SCRAPE", "PAYLOAD", batch,
                                              "market/price_scrapes_history.json", True)

    rng = np.random.RandomState(48)
    po = []
    for week in pd.date_range(HISTORY_START, HISTORY_END, freq="W-MON").date:
        po.extend(po_lines_for_week(rng, week, products, HISTORY_END))
    po_df = pd.DataFrame(po, columns=["PO_NUMBER", "PO_LINE", "SUPPLIER_CODE", "SKU", "DC_CODE", "ORDER_DATE",
                                      "EXPECTED_DELIVERY_DATE", "ACTUAL_DELIVERY_DATE", "ORDER_QTY", "RECEIVED_QTY",
                                      "UNIT_COST", "STATUS"])
    counts["ERP.PURCHASE_ORDER_LINE"] = load(session, po_df, "ERP", "PURCHASE_ORDER_LINE", batch, "erp/purchase_orders_history.csv", True)

    tiers = dict(zip(members["MEMBER_ID"], members["LOYALTY_TIER"]))
    fb = feedback_rows(member_lines(pos, products, tiers), HISTORY_END)
    fb += social_rows(list(pd.date_range(date(2025, 7, 1), HISTORY_END).date), HISTORY_END)
    counts["FEEDBACK.CUSTOMER_FEEDBACK"] = load(session, feedback_frame(fb), "FEEDBACK", "CUSTOMER_FEEDBACK", batch,
                                                "feedback/voice_history.json", True)
    return {"mode": "BASELINE", "history": [str(HISTORY_START), str(HISTORY_END)], "rows": counts}


def next_day(session):
    last = session.sql(f"SELECT MAX(BUSINESS_DATE) FROM {BRONZE}.POS.SALES_LINE").collect()[0][0]
    if last is None:
        raise ValueError("Bronze is empty: run PLATFORM.PIPELINE.GENERATE('BASELINE') first.")
    d = last + timedelta(days=1)
    batch, tag = f"DRIP-{d:%Y%m%d}", f"{d:%Y-%m-%d}"
    issues = {r["ISSUE"] for r in session.sql(
        "SELECT ISSUE FROM PLATFORM.PIPELINE.PLANTED_ISSUE WHERE ENABLED").collect()}
    rng = np.random.RandomState(1_000_000 + (d - HISTORY_START).days)
    products = gen_products()
    counts = {}

    # POS: about as many lines a day as the history, with the brands' growth trends carried on.
    total_days = (HISTORY_END - HISTORY_START).days + 1
    t = (d - HISTORY_START).days / total_days
    weights = np.array([BRAND_WEIGHT.get(b, 1.0) for b in products["brand_key"]])
    weights = weights / weights.sum()
    n = int(rng.randint(650, 830))
    picks = []
    while len(picks) < n:
        cand = rng.choice(len(products), size=n, p=weights)
        g = np.array([BRAND_GROWTH.get(b, 0.0) for b in products["brand_key"].values[cand]])
        ok = rng.random_sample(n) < np.clip(1.0 + g * t, 0.3, 1.7) / 1.7
        picks.extend(cand[ok].tolist())
    idx = np.array(picks[:n])
    retail = products["unit_retail"].values[idx]
    qty = rng.choice([1, 1, 1, 2, 2, 3], size=n)
    cust = np.where(rng.random_sample(n) < 0.65, rng.randint(1, 150001, size=n), 0)
    active = [r["PROMO_CODE"] for r in session.sql(
        f"SELECT PROMO_CODE FROM {BRONZE}.ERP.PROMOTION WHERE '{tag}'::DATE BETWEEN START_DATE AND END_DATE").collect()]
    has_promo = (rng.random_sample(n) < 0.15) & (len(active) > 0)
    promo = [active[int(rng.randint(0, len(active)))] if hp else 0 for hp in has_promo]
    disc = np.where(has_promo, retail * 0.2, 0.0)
    tx = pd.DataFrame({"seq": np.arange(1, n + 1), "business_date": [d] * n, "store_key": rng.randint(1, 61, size=n),
                       "product_key": products["product_key"].values[idx], "customer_key": cust,
                       "promotion_key": promo, "qty": qty, "unit_price": np.round(retail, 2),
                       "discount": np.round(disc * qty, 2), "net": np.round((retail - disc) * qty, 2)})
    pos = pos_frame(tx, products, None, rng, txn_prefix=f"TXN{d:%Y%m%d}")
    if "UNKNOWN_STORE" in issues:
        pos.loc[pos.sample(frac=0.01, random_state=1).index, "STORE_CODE"] = "S999"
    if "NULL_SKU" in issues:
        pos.loc[pos.sample(frac=0.005, random_state=2).index, "SKU"] = None
    if "DUPLICATE_LINES" in issues:
        pos = pd.concat([pos, pos.sample(frac=0.02, random_state=3)], ignore_index=True)
    counts["POS.SALES_LINE"] = load(session, pos, "POS", "SALES_LINE", batch, f"pos/{tag}/sales_lines.csv")

    # WMS: tonight's snapshot of a sampled range in every store (unless the file is late).
    if "LATE_STOCK_FILE" not in issues:
        sampled = rng.choice(products["sku"].values, size=500, replace=False)
        m = STORE_COUNT * len(sampled)
        soh = np.maximum(0, rng.lognormal(2.5, 1.2, size=m).astype(int))
        if "NEGATIVE_STOCK" in issues:
            soh[rng.random_sample(m) < 0.002] = -int(rng.randint(1, 20))
        wms = pd.DataFrame({"SNAPSHOT_DATE": [d] * m, "STORE_CODE": np.repeat([s[0] for s in STORES], len(sampled)),
                            "SKU": np.tile(sampled, STORE_COUNT), "ON_HAND": soh,
                            "ON_ORDER": np.where(soh < 5, rng.randint(0, 20, size=m), 0),
                            "RECEIVED_QTY": np.where(rng.random_sample(m) < 0.3, rng.randint(0, 10, size=m), 0),
                            "DAYS_SINCE_LAST_SALE": rng.randint(0, 14, size=m)})
        counts["WMS.STOCK_SNAPSHOT"] = load(session, wms, "WMS", "STOCK_SNAPSHOT", batch, f"wms/{tag}/stock_snapshot.csv")

    # ERP: deliveries due today re-send their PO line with the receipt; Mondays raise new orders.
    due = session.sql(f"""
        SELECT PO_NUMBER, PO_LINE, SUPPLIER_CODE, SKU, DC_CODE, ORDER_DATE, EXPECTED_DELIVERY_DATE, ORDER_QTY, UNIT_COST
        FROM {BRONZE}.ERP.PURCHASE_ORDER_LINE
        QUALIFY ROW_NUMBER() OVER (PARTITION BY PO_NUMBER, PO_LINE ORDER BY _LOADED_AT DESC) = 1
          AND STATUS = 'OPEN' AND EXPECTED_DELIVERY_DATE <= '{tag}'::DATE""").to_pandas()
    sup_brand = {SUPPLIERS[b[2] - 1][2]: b[1] for b in BRANDS}
    receipts = []
    for r in due.itertuples(index=False):
        expected, ordered = as_date(r.EXPECTED_DELIVERY_DATE), int(r.ORDER_QTY)
        p = BASE_DIFOT[sup_brand[r.SUPPLIER_CODE]] / 100
        if h(r.PO_NUMBER, "difot") < p:
            actual, recv = expected, ordered
        elif h(r.PO_NUMBER, "mode") < 0.6:
            actual, recv = expected + timedelta(days=1 + int(h(r.PO_NUMBER, "late") * 5)), ordered
        else:
            actual, recv = expected, ordered - 1 - int(h(r.PO_NUMBER, "short") * (ordered // 4))
        if actual <= d:
            receipts.append((r.PO_NUMBER, int(r.PO_LINE), r.SUPPLIER_CODE, r.SKU, r.DC_CODE, as_date(r.ORDER_DATE),
                             expected, actual, ordered, recv, float(r.UNIT_COST), "DELIVERED"))
    new_po = po_lines_for_week(rng, d, products, d) if d.weekday() == 0 else []
    cols = ["PO_NUMBER", "PO_LINE", "SUPPLIER_CODE", "SKU", "DC_CODE", "ORDER_DATE", "EXPECTED_DELIVERY_DATE",
            "ACTUAL_DELIVERY_DATE", "ORDER_QTY", "RECEIVED_QTY", "UNIT_COST", "STATUS"]
    counts["ERP.PURCHASE_ORDER_LINE"] = load(session, pd.DataFrame(receipts + new_po, columns=cols), "ERP",
                                             "PURCHASE_ORDER_LINE", batch, f"erp/{tag}/purchase_orders.csv")

    # MARKET: competitor prices are scraped on Mondays.
    if d.weekday() == 0:
        elig = products[products["category"].isin(["Nappies & Wipes", "Feeding"])].reset_index(drop=True)
        docs = []
        for i in rng.choice(len(elig), size=50, replace=False):
            p = elig.iloc[int(i)]
            for comp in COMPETITORS:
                docs.append({"retailer": comp, "sku": p["sku"],
                             "shelf_price": round(p["unit_retail"] * (1 + rng.uniform(-0.15, 0.05)), 2),
                             "our_price": round(p["unit_retail"], 2), "observed_at": f"{tag}T06:00:00+10:00"})
        counts["MARKET.PRICE_SCRAPE"] = load_json(session, docs, "MARKET", "PRICE_SCRAPE", "PAYLOAD", batch,
                                                  f"market/{tag}/price_scrape.json")

    # FEEDBACK: surveys, reviews and care emails on today's member purchases, plus social posts.
    tiers = {r["MEMBER_ID"]: r["LOYALTY_TIER"] for r in session.sql(
        f"SELECT MEMBER_ID, LOYALTY_TIER FROM {BRONZE}.CRM.LOYALTY_MEMBER").collect()}
    fb = feedback_rows(member_lines(pos.drop_duplicates("TXN_ID"), products, tiers), d)
    fb += social_rows([d], d)
    counts["FEEDBACK.CUSTOMER_FEEDBACK"] = load(session, feedback_frame(fb), "FEEDBACK", "CUSTOMER_FEEDBACK", batch,
                                                f"feedback/{tag}/voice.json")
    return {"mode": "NEXT_DAY", "business_date": tag, "planted_issues": sorted(issues), "rows": counts}


def run(session, mode):
    mode = (mode or "NEXT_DAY").upper()
    session.sql("""MERGE INTO PLATFORM.PIPELINE.PLANTED_ISSUE t USING (
        SELECT * FROM VALUES
          ('DUPLICATE_LINES', 'Stores re-send 2% of POS lines. Silver deduplicates them; bronze warns.'),
          ('UNKNOWN_STORE',   '1% of POS lines carry store code S999, which the ERP does not know. Blocks at silver.'),
          ('NULL_SKU',        '0.5% of POS lines arrive without a SKU. Blocks at silver.'),
          ('NEGATIVE_STOCK',  'A few stock snapshot rows are negative. Blocks at silver.'),
          ('LATE_STOCK_FILE', 'The WMS snapshot does not arrive. Freshness warnings in bronze and gold.')
        AS v(ISSUE, DESCRIPTION)) s ON t.ISSUE = s.ISSUE
        WHEN NOT MATCHED THEN INSERT (ISSUE, ENABLED, DESCRIPTION, CHANGED_BY, CHANGED_AT)
             VALUES (s.ISSUE, FALSE, s.DESCRIPTION, CURRENT_USER(), CURRENT_TIMESTAMP())""").collect()
    result = baseline(session) if mode == "BASELINE" else next_day(session)
    run_id = task_run_id(session)
    session.sql("INSERT INTO PLATFORM.OPS.PIPELINE_STEP_LOG (RUN_GROUP_ID, STEP, STATUS, ROWS_AFFECTED, MESSAGE) "
                "SELECT ?, ?, 'SUCCEEDED', ?, ?",
                params=[run_id or "MANUAL", f"GENERATE_{mode}", sum(result["rows"].values()), json.dumps(result)]).collect()
    return result
$$;

DEFINE PROCEDURE PLATFORM.PIPELINE.DQ_GATE(STAGE VARCHAR, DATABASE_NAME VARCHAR)
RETURNS VARIANT
LANGUAGE PYTHON
RUNTIME_VERSION = '3.11'
PACKAGES = ('snowflake-snowpark-python')
HANDLER = 'run'
COMMENT = 'Evaluates every data-quality expectation in a layer database, records them in PLATFORM.OPS.DQ_RESULT, and fails if a blocking one (not WARN_*) is violated.'
EXECUTE AS OWNER
AS
$$
import json


def run(session, stage, database_name):
    db = database_name.upper()
    try:
        run_id = session.sql("SELECT SYSTEM$TASK_RUNTIME_INFO('CURRENT_TASK_GRAPH_RUN_GROUP_ID')").collect()[0][0]
    except Exception:
        run_id = None
    run_id = run_id or "MANUAL-" + session.sql("SELECT TO_CHAR(CURRENT_TIMESTAMP(), 'YYYYMMDD-HH24MISS')").collect()[0][0]
    tables = session.sql(f"""SELECT TABLE_SCHEMA, TABLE_NAME FROM {db}.INFORMATION_SCHEMA.TABLES
                             WHERE TABLE_TYPE = 'BASE TABLE' AND TABLE_SCHEMA <> 'INFORMATION_SCHEMA'
                               AND REGEXP_LIKE(TABLE_SCHEMA || '.' || TABLE_NAME, '^[A-Z_][A-Z0-9_$]*[.][A-Z_][A-Z0-9_$]*$')
                             ORDER BY 1, 2""").collect()
    results, skipped = [], []
    for t in tables:
        # Plain names: the persist procedure rejects quoted identifiers, and every
        # core object name is a simple upper-case identifier.
        fqn = f'{db}.{t["TABLE_SCHEMA"]}.{t["TABLE_NAME"]}'
        refs = session.sql(f"""SELECT COUNT(*) AS N FROM TABLE({db}.INFORMATION_SCHEMA.DATA_METRIC_FUNCTION_REFERENCES(
                                 REF_ENTITY_NAME => '{fqn}', REF_ENTITY_DOMAIN => 'TABLE'))""").collect()[0]["N"]
        if not refs:
            continue
        try:
            # The _PERSIST_RESULT variant has side effects, which an owner's-rights
            # procedure may not call; history still fills from the DMF schedules.
            rows = session.sql(f"""SELECT * FROM TABLE(SYSTEM$EVALUATE_DATA_QUALITY_EXPECTATIONS(
                                     REF_ENTITY_NAME => '{fqn}'))""").collect()
        except Exception as e:
            skipped.append({"table": fqn, "error": str(e)[:200]})
            continue
        for r in rows:
            d = r.as_dict()
            name = d.get("EXPECTATION_NAME") or ""
            violated = str(d.get("EXPECTATION_VIOLATED")).upper() == "TRUE"
            results.append({"table": f'{db}.{t["TABLE_SCHEMA"]}.{t["TABLE_NAME"]}',
                            "metric": f'{d.get("METRIC_DATABASE")}.{d.get("METRIC_SCHEMA")}.{d.get("METRIC_NAME")}',
                            "columns": str(d.get("ARGUMENTS") or ""), "expectation": name,
                            "expression": d.get("EXPECTATION_EXPRESSION"), "value": d.get("VALUE"),
                            "violated": violated, "blocking": not name.upper().startswith("WARN_")})
    # Replace this run's rows for the stage, so an automatic retry does not double them.
    session.sql("BEGIN").collect()
    session.sql("DELETE FROM PLATFORM.OPS.DQ_RESULT WHERE RUN_GROUP_ID = ? AND STAGE = ?", params=[run_id, stage.upper()]).collect()
    if results:
        session.sql("""INSERT INTO PLATFORM.OPS.DQ_RESULT (RUN_GROUP_ID, STAGE, CHECKED_AT, TABLE_FQN, METRIC_NAME, COLUMNS,
                         EXPECTATION_NAME, EXPECTATION_EXPRESSION, VALUE, VIOLATED, BLOCKING)
                       SELECT ?, ?, CURRENT_TIMESTAMP(), f.value:table::VARCHAR, f.value:metric::VARCHAR, f.value:columns::VARCHAR,
                              f.value:expectation::VARCHAR, f.value:expression::VARCHAR, f.value:value,
                              f.value:violated::BOOLEAN, f.value:blocking::BOOLEAN
                       FROM TABLE(FLATTEN(PARSE_JSON(?))) f""",
                    params=[run_id, stage.upper(), json.dumps(results)]).collect()
    session.sql("COMMIT").collect()
    failing = [r for r in results if r["violated"] and r["blocking"]]
    warnings = [r for r in results if r["violated"] and not r["blocking"]]
    summary = {"stage": stage.upper(), "database": db, "run_group_id": run_id, "expectations": len(results),
               "blocking_failures": [f'{r["table"]}: {r["expectation"]} (value {r["value"]})' for r in failing],
               "warnings": [f'{r["table"]}: {r["expectation"]} (value {r["value"]})' for r in warnings],
               "not_evaluated": skipped}
    if failing:
        raise Exception(f"Data-quality gate {stage.upper()} failed: " + "; ".join(summary["blocking_failures"][:10]))
    return summary
$$;

DEFINE PROCEDURE PLATFORM.PIPELINE.FINALIZE_RUN()
RETURNS VARIANT
LANGUAGE PYTHON
RUNTIME_VERSION = '3.11'
PACKAGES = ('snowflake-snowpark-python')
HANDLER = 'run'
COMMENT = 'Task graph finalizer: records the run in PLATFORM.OPS.PIPELINE_RUN and emails the owner if any step failed.'
EXECUTE AS OWNER
AS
$$
import json

OWNER_EMAIL = "{{ owner_email }}"


def run(session):
    info = session.sql("""SELECT SYSTEM$TASK_RUNTIME_INFO('CURRENT_TASK_GRAPH_ID') AS GID,
                                 SYSTEM$TASK_RUNTIME_INFO('CURRENT_TASK_GRAPH_RUN_GROUP_ID') AS RUN_ID,
                                 SYSTEM$TASK_RUNTIME_INFO('CURRENT_TASK_GRAPH_NAME') AS GRAPH""").collect()[0]
    if not info["RUN_ID"]:
        return {"status": "not in a task graph run"}
    # This run's tasks only: filter on the graph id and run group, latest attempt of each.
    tasks = session.sql("""
        SELECT NAME, STATE, ERROR_MESSAGE, QUERY_START_TIME, COMPLETED_TIME
        FROM TABLE(PLATFORM.INFORMATION_SCHEMA.TASK_HISTORY(GRAPH_ID => ?, RESULT_LIMIT => 10000))
        WHERE GRAPH_RUN_GROUP_ID = ? AND NAME <> 'FINALIZE'
        QUALIFY ROW_NUMBER() OVER (PARTITION BY NAME ORDER BY ATTEMPT_NUMBER DESC, QUERY_START_TIME DESC NULLS LAST) = 1""",
        params=[info["GID"], info["RUN_ID"]]).collect()
    failed = [t for t in tasks if t["STATE"] in ("FAILED", "FAILED_AND_AUTO_SUSPENDED", "CANCELLED")]
    status = "FAILED" if failed else "SUCCEEDED"
    day = session.sql("""SELECT MAX(TRY_PARSE_JSON(MESSAGE):business_date::DATE) FROM PLATFORM.OPS.PIPELINE_STEP_LOG
                         WHERE RUN_GROUP_ID = ? AND STEP LIKE 'GENERATE%'""", params=[info["RUN_ID"]]).collect()[0][0]
    details = {"tasks": {t["NAME"]: t["STATE"] for t in tasks},
               "errors": {t["NAME"]: (t["ERROR_MESSAGE"] or "")[:500] for t in failed}}
    emailed = False
    if failed:
        dq = session.sql("""SELECT STAGE, TABLE_FQN, EXPECTATION_NAME, VALUE::VARCHAR AS V FROM PLATFORM.OPS.DQ_RESULT
                            WHERE RUN_GROUP_ID = ? AND VIOLATED AND BLOCKING ORDER BY STAGE, TABLE_FQN""",
                         params=[info["RUN_ID"]]).collect()
        body = (f"The Baby Mart core pipeline run {info['RUN_ID']} failed (business date {day}).\n\n"
                + "\n".join(f"- {t['NAME']}: {(t['ERROR_MESSAGE'] or '')[:300]}" for t in failed)
                + ("\n\nBlocking data-quality failures:\n" + "\n".join(
                    f"- [{r['STAGE']}] {r['TABLE_FQN']}: {r['EXPECTATION_NAME']} = {r['V']}" for r in dq) if dq else "")
                + "\n\nDownstream steps were skipped, so gold still holds the last good data. "
                  "Fix the cause, then: EXECUTE TASK GRAPH PLATFORM.PIPELINE.DRIP_GRAPH RETRY LAST;")
        try:
            session.sql("CALL SYSTEM$SEND_EMAIL('PLATFORM_EMAIL_INT', ?, ?, ?)",
                        params=[OWNER_EMAIL, f"[RETAIL_APJ_AWS] Core pipeline failed ({day})", body]).collect()
            emailed = True
        except Exception as e:  # an unverified address must not fail the finalizer
            details["email_error"] = str(e)[:300]
    details["emailed"] = emailed
    # STARTED_AT comes from TASK_HISTORY inside SQL: a timestamp bound from Python
    # loses its time zone and is read back in the session's.
    session.sql("""MERGE INTO PLATFORM.OPS.PIPELINE_RUN t
                   USING (SELECT ? AS RUN_GROUP_ID,
                                 (SELECT MIN(QUERY_START_TIME)
                                  FROM TABLE(PLATFORM.INFORMATION_SCHEMA.TASK_HISTORY(GRAPH_ID => ?, RESULT_LIMIT => 10000))
                                  WHERE GRAPH_RUN_GROUP_ID = ? AND NAME <> 'FINALIZE') AS STARTED_AT) s
                   ON t.RUN_GROUP_ID = s.RUN_GROUP_ID
                   WHEN MATCHED THEN UPDATE SET FINISHED_AT = CURRENT_TIMESTAMP(), STATUS = ?, FAILED_TASKS = PARSE_JSON(?),
                        BUSINESS_DATE = ?, DETAILS = PARSE_JSON(?)
                   WHEN NOT MATCHED THEN INSERT (RUN_GROUP_ID, GRAPH_NAME, STARTED_AT, FINISHED_AT, STATUS, FAILED_TASKS, BUSINESS_DATE, DETAILS)
                        VALUES (s.RUN_GROUP_ID, ?, s.STARTED_AT, CURRENT_TIMESTAMP(), ?, PARSE_JSON(?), ?, PARSE_JSON(?))""",
                params=[info["RUN_ID"], info["GID"], info["RUN_ID"],
                        status, json.dumps([t["NAME"] for t in failed]), day, json.dumps(details),
                        info["GRAPH"], status, json.dumps([t["NAME"] for t in failed]), day, json.dumps(details)]).collect()
    return {"run_group_id": info["RUN_ID"], "status": status, "failed": [t["NAME"] for t in failed], "emailed": emailed}
$$;

GRANT USAGE ON SCHEMA PLATFORM.PIPELINE TO ROLE DEMO_USER;
GRANT SELECT ON TABLE PLATFORM.PIPELINE.PLANTED_ISSUE TO ROLE DEMO_USER;
