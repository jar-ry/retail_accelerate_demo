# The synthetic data

Every row in `data/` is synthetic. Baby Mart is a made-up specialty baby retailer with 60 stores across Australia and a loyalty programme. The customers are invented; the brand names are real companies, used for illustration only: none of their sales or campaigns here are real.

## What's in the files

`data/<SCHEMA>.<TABLE>.parquet`, one file per table, loaded by `sql/setup.sql` with `COPY INTO ... MATCH_BY_COLUMN_NAME`. About 1.2 million rows and 31 MB in total.

| Table | Rows | What it holds |
|---|---|---|
| `CAMPAIGN.CUSTOMER_FEATURES`, `CUSTOMER_CONTACT`, `CUSTOMER_SIGNALS` | 150,000 each | Members: life stage, value, affinity, what they're due to buy next, consent |
| `CAMPAIGN.CAMPAIGN`, `AUDIENCE`, `AUDIENCE_MEMBER` | 10, 9, 191,388 | Ten campaigns, July 2025 to May 2026, with their audiences; 19,091 members are in holdouts |
| `CAMPAIGN.CAMPAIGN_EVENT` | 422,045 | Sends, opens, clicks, conversions, unsubscribes, complaints, bounces and replies |
| `CAMPAIGN.VOICE_ITEM`, `VOICE_TEXT`, `VOICE_ENRICHMENT` | 29,222, 3,609, 3,609 | Surveys, reviews, care contacts, social posts and campaign replies, and Cortex AI's reading of each text |
| `CAMPAIGN.NEXT_BEST_PRODUCT` | 42,132 | Each member's next likely purchase |
| `CAMPAIGN.OFFER`, `CHANNEL`, `CHANNEL_PLAN`, `CONTENT_VARIANT`, `RESPONSE_MODEL`, `CMP_SETTING` | small | Offers, channel costs, content, the simulator's response model, and alert thresholds |
| `CAMPAIGN.SUPPLY_POSITION`, `ANALYTICS.STOCK_ALERTS` | 360, 8 | Each store's supply status by brand, which the stock guardrail reads |
| `CURATED.DIM_PRODUCT`, `DIM_BRAND`, `DIM_STORE`, `DIM_DATE`, `FACT_COMPETITOR_PRICING` | small to 19,400 | Products, stores, the fiscal calendar and competitor prices |

The ideas board, the learnings, the alert log and the agent run log ship empty and fill as you use the app.

## How it was made

Python generators with fixed seeds built the members, products and stores. SQL then built the campaign history: each campaign's audience was split at random into treated and holdout, and a response model generated every member's events, so lift is measurable the way it would be on real data. Customer voice was generated from templates over real purchases, stores and dates, then read by `AI_SENTIMENT` and `AI_CLASSIFY`; that reading ships in `VOICE_ENRICHMENT`, so setup doesn't re-run it. The files are a snapshot of that build, so the numbers are the same on every install, and they match the sample mode.

The campaign clock is 7 May 2026. The app reads it as a fixed date.

## The planted stories

1. **camp-001 is live and backfiring.** *Crawler Nappies Surge – Loyalty Push* promotes Rascal + Friends while many of its members' home stores are out of it. Members at short stores convert below the holdout, the replies are mostly negative and about empty shelves, and the Overview raises a stock-conflict alert. The investigator should name stock as the root cause.
2. **camp-004 was paused on unsubscribes.** *Gold Member Early Access – Winter Sale* went over the unsubscribe limit; its alert offers to suppress the treated members who had complained about price.
3. **Channel and timing matter.** In the measured history, SMS beats email on *Back to Childcare*, the win-back campaign lifts, and the Black Friday car-seat campaign shows no lift over its holdout.
4. **Bugaboo is overstocked.** Ask the builder who to tell about it, and whether an offer pays for itself.

The agents should find each of these from the data alone. If you change the data, rerun the suggested questions and check the answers still hold.
