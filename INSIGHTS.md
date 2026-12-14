# Olist - key insights (Jan 2017 - Aug 2018)

Source: `04_analysis.ipynb`, built on the marts in `02_warehouse.ipynb` and the metrics in `metrics.yml`.
Monetary values are Brazilian reais (BRL). Total: 13.59M GMV, 98,666 orders with items, AOV 137.75.

## The story in four lines
1. **Growth was volume-driven and stalled in 2018.** GMV +137% year over year (Jan-Aug), orders +137%, AOV flat at about 137; monthly GMV has been flat at 0.85-1.0M since Jan 2018.
2. **Customers do not come back.** 97% of buyers buy once (repeat rate 3.04%); 94.4% of net revenue comes from one-time buyers.
3. **Late delivery is concentrated, not constant.** 8.1% overall, but three months (Nov 2017, Feb 2018, Mar 2018) hold about 46% of all late deliveries; the north/northeast and RJ are the weak regions.
4. **Lateness is what customers punish.** On-time orders score 4.29, late orders 2.57; the score collapses once an order is more than 3 days late.

## Sales
- Orders per month grew from 789 (Jan 2017) to 6,452 (Aug 2018); GMV 7.1x.
- Black Friday (2017-11-24) = 1,176 orders and 152,654 GMV in one day, about 5.7x a normal day and about 15% of November's GMV. Do not use Nov 2017 as a baseline; Dec 2017 fell 26.4%.
- 18 of 74 categories make 80% of GMV; the largest (health_beauty) is only 9.3%.
- bed_bath_table leads on items sold (11,115, avg price about 93); watches_gifts leads on value per item (about 201).

## Customer
- Month-1 retention 0.48%; afterwards about 0.2-0.35% per month.
- Repeat buyers (2,887) spend about 260 vs about 138 for one-time buyers, but are only 5.6% of revenue.
- Top 10% of buyers = 41.1% of net revenue; largest segment by revenue = one-time high-value buyers from long ago (22.2% of buyers, 42.0% of revenue).

## Operations
- Late rate: SP 5.9%, MG 5.6%, PR 5.0% vs AL 23.9%, MA 19.7%, PI 16.0%, CE 15.3%.
- RJ: 12,350 orders, 13.5% late; SP + RJ = about 52% of all late deliveries.
- Late rate is partly an estimate-quality problem: AM is the slowest (26.4 days) yet only 4.1% late.
- Worst sellers with 30+ orders are 23-35% late, mostly in SP and the south; small samples, use as a watch-list.

## Experience
- Score by delay: on time 4.29 | 1-3 days late 3.77 | 4-7 days 2.32 | 8-14 days 1.75 | 15+ days 1.71.
- 65.6% of reviewed late orders are 4+ days late: that is where prevention pays most.
- Lowest-rated categories: office_furniture 3.49, fixed_telephony 3.71; bed_bath_table has the biggest pool of below-average reviews (3.90 on 9,295 orders).

## Recommended actions
1. Cut 4+ day delays first: proactive notice and compensation when an order passes its estimated date by day 3.
2. Set delivery estimates by region (north/northeast, RJ) so promises match reality, and add capacity before promotions.
3. Put the second-purchase offer in the first weeks after delivery, and exclude customers whose first order was late.
4. Review the 10 worst sellers with a delivery SLA.

## Limits
- Correlation, not causation: late -> low score is strong, but not an experiment.
- Reviews cover only responding customers; `unknown` category affects 1.4% of items; 2016 and late 2018 are excluded as too sparse.
- Month-12 retention uses 8 small cohorts; seller rankings use 30-96 orders each.

## Open questions worth one query each
- Do customers whose first order was late repeat less than those whose first order was on time?
- Which states and sellers drove the Feb-Mar 2018 late-delivery spike?
- How many reviewed orders were never delivered (the `None` row, average 1.75)?
