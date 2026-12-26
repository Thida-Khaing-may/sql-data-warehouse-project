# Data Quality Findings

Problems found while profiling the six source files, and how the Silver layer handles each one.
Counts were measured on the source CSV files. The queries are in
[`tests/explore_data_issues.sql`](../tests/explore_data_issues.sql), and the checks that prove
the fixes are in [`tests/quality_checks_silver.sql`](../tests/quality_checks_silver.sql).

**⭐ = my own finding, beyond the course.**

## CRM: customers (`cust_info.csv`, 18,494 rows)

| Problem | Rows | Fix in Silver |
|---|---:|---|
| Customer id missing | 4 | Row removed: it cannot be linked to anything |
| Same customer id more than once | 6 extra rows | Keep only the newest record (`ROW_NUMBER` by create date) |
| Leading/trailing spaces in first / last name | 17 / 22 | `TRIM` |
| Marital status as codes `M`, `S` (7 blank) | all | Married, Single, `n/a` |
| Gender as codes `M`, `F` (4,578 blank) | all | Female, Male, `n/a` (filled from the ERP in Gold when possible) |

Result: **18,494 → 18,484** customers.

## CRM: products (`prd_info.csv`, 397 rows)

| Problem | Rows | Fix in Silver |
|---|---:|---|
| Key mixes category and product (`CO-RF-FR-R92B-58`) | all | Split into `cat_id` = `CO_RF` and `prd_key` = `FR-R92B-58` |
| Missing cost | 2 | Set to 0 |
| Product line as codes with a trailing space (`R `), 17 blank | all | Mountain, Road, Other Sales, Touring, `n/a` |
| End date before start date | 200 | End date rebuilt: one day before the next version starts (`LEAD`) |
| ⭐ Category `CO_PE` (7 pedal products) not in the ERP category table | 7 | Category shown as `n/a` in Gold instead of NULL |

Result: 397 product versions, **295 current products**, exactly one current version each.

## CRM: sales (`sales_details.csv`, 60,398 rows)

| Problem | Rows | Fix in Silver |
|---|---:|---|
| Dates stored as numbers (`20101229`) | all | Converted to `DATE` |
| Invalid order dates (`0` or wrong length) | 19 | Set to NULL (no fake dates invented) |
| Sales missing / zero or negative / not equal to quantity × price | 8 / 5 / 20 | Sales rebuilt as quantity × \|price\| |
| Price missing / zero or negative | 7 / 5 | Derived as sales ÷ quantity |

A line can have several problems: **35 distinct order lines** are affected. After cleaning, every line
satisfies **sales = quantity × price**, and no order date is after its ship or due date.

## ERP: customers (`CUST_AZ12.csv`, 18,484 rows)

| Problem | Rows | Fix in Silver |
|---|---:|---|
| Id has an extra `NAS` prefix (`NASAW00011000`) | 11,042 | Prefix removed, so it matches the CRM key |
| Birthdate in the future | 16 | Set to NULL |
| ⭐ Birthdate more than 100 years ago (oldest: 1916) | 22* | Set to NULL: unrealistic for a customer |
| Gender in many spellings (`F`, `M `, spaces, blanks) | 1,485 | Female, Male, `n/a` |

\* Measured in December 2026. The rule compares with today's date, so the number can change over time.

## ERP: locations (`LOC_A101.csv`, 18,484 rows)

| Problem | Rows | Fix in Silver |
|---|---:|---|
| Id contains a dash (`AW-00011000`) | all | Dash removed, so it matches the CRM key |
| One country written several ways: `USA` (2,591), `US` (1,500), `DE` (566) | 4,657 | United States, Germany |
| Country empty or only spaces | 337 | `n/a` |

## ERP: categories (`PX_CAT_G1V2.csv`, 37 rows)

No problems found. Text is trimmed as a safety step.

## Integration (handled in Gold)

| Situation | Rule |
|---|---|
| CRM and ERP disagree on gender | The CRM is the master source |
| CRM gender missing, ERP has it | The ERP value is used |
| A product's category id does not exist in the ERP | Category = `n/a` |
