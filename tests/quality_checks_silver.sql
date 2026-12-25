/*
===============================================================================
 Quality Checks : Silver Layer
===============================================================================
 Purpose:
     Proves that the Silver cleaning rules worked. Checks for:
     - NULL or duplicate primary keys
     - unwanted spaces in text
     - standardized values in low-cardinality columns (codes decoded)
     - invalid dates and wrong date order
     - the business rule sales = quantity x price

 How to use:
     Run after EXEC silver.load_silver;
     Every check marked "Expectation: no result" must return NO ROWS.
     A returned row is a problem to investigate.
     Tip: replace silver. with bronze. to see the problems BEFORE cleaning.
===============================================================================
*/

USE DataWarehouse;
GO

-- =============================================================================
-- silver.crm_cust_info
-- =============================================================================

-- NULL or duplicate primary key. Expectation: no result
SELECT cst_id, COUNT(*) AS occurrences
FROM silver.crm_cust_info
GROUP BY cst_id
HAVING COUNT(*) > 1 OR cst_id IS NULL;

-- Unwanted spaces. Expectation: no result
SELECT cst_key, cst_firstname, cst_lastname
FROM silver.crm_cust_info
WHERE cst_key       != TRIM(cst_key)
   OR cst_firstname != TRIM(cst_firstname)
   OR cst_lastname  != TRIM(cst_lastname);

-- Standardization. Expectation: Single, Married, n/a  /  Female, Male, n/a
SELECT DISTINCT cst_marital_status FROM silver.crm_cust_info;
SELECT DISTINCT cst_gndr           FROM silver.crm_cust_info;

-- Row count. Expectation: 18,484 (18,494 in bronze - 4 without id - 6 duplicates)
SELECT COUNT(*) AS customers FROM silver.crm_cust_info;

-- =============================================================================
-- silver.crm_prd_info
-- =============================================================================

-- NULL or duplicate primary key. Expectation: no result
SELECT prd_id, COUNT(*) AS occurrences
FROM silver.crm_prd_info
GROUP BY prd_id
HAVING COUNT(*) > 1 OR prd_id IS NULL;

-- Unwanted spaces. Expectation: no result
SELECT prd_nm FROM silver.crm_prd_info
WHERE prd_nm != TRIM(prd_nm);

-- NULL or negative cost. Expectation: no result
SELECT prd_id, prd_cost FROM silver.crm_prd_info
WHERE prd_cost IS NULL OR prd_cost < 0;

-- Standardization. Expectation: Mountain, Road, Other Sales, Touring, n/a
SELECT DISTINCT prd_line FROM silver.crm_prd_info;

-- End date before start date. Expectation: no result
SELECT prd_id, prd_key, prd_start_dt, prd_end_dt
FROM silver.crm_prd_info
WHERE prd_end_dt < prd_start_dt;

-- Exactly one current version per product. Expectation: no result
SELECT prd_key, COUNT(*) AS current_versions
FROM silver.crm_prd_info
WHERE prd_end_dt IS NULL
GROUP BY prd_key
HAVING COUNT(*) != 1;

-- =============================================================================
-- silver.crm_sales_details
-- =============================================================================

-- Order date after ship date or due date. Expectation: no result
SELECT sls_ord_num, sls_order_dt, sls_ship_dt, sls_due_dt
FROM silver.crm_sales_details
WHERE sls_order_dt > sls_ship_dt
   OR sls_order_dt > sls_due_dt;

-- Business rule: sales = quantity x price, all positive. Expectation: no result
SELECT sls_ord_num, sls_sales, sls_quantity, sls_price
FROM silver.crm_sales_details
WHERE sls_sales != sls_quantity * sls_price
   OR sls_sales IS NULL OR sls_quantity IS NULL OR sls_price IS NULL
   OR sls_sales <= 0    OR sls_quantity <= 0    OR sls_price <= 0;

-- Information only: order dates that were invalid in the source. Expectation: 19
SELECT COUNT(*) AS missing_order_dates
FROM silver.crm_sales_details
WHERE sls_order_dt IS NULL;

-- =============================================================================
-- silver.erp_cust_az12
-- =============================================================================

-- Birthdates must be realistic. Expectation: no result
SELECT cid, bdate FROM silver.erp_cust_az12
WHERE bdate > GETDATE()
   OR bdate < DATEADD(YEAR, -100, GETDATE());

-- Every ERP id must match a CRM customer ('NAS' removed). Expectation: no result
SELECT a.cid
FROM silver.erp_cust_az12 a
LEFT JOIN silver.crm_cust_info c ON a.cid = c.cst_key
WHERE c.cst_key IS NULL;

-- Standardization. Expectation: Female, Male, n/a
SELECT DISTINCT gen FROM silver.erp_cust_az12;

-- =============================================================================
-- silver.erp_loc_a101
-- =============================================================================

-- Every location id must match a CRM customer ('-' removed). Expectation: no result
SELECT l.cid
FROM silver.erp_loc_a101 l
LEFT JOIN silver.crm_cust_info c ON l.cid = c.cst_key
WHERE c.cst_key IS NULL;

-- Standardization. Expectation: no DE, US, USA or blanks; 'n/a' for unknown
SELECT DISTINCT cntry FROM silver.erp_loc_a101 ORDER BY cntry;

-- =============================================================================
-- silver.erp_px_cat_g1v2
-- =============================================================================

-- Unwanted spaces. Expectation: no result
SELECT * FROM silver.erp_px_cat_g1v2
WHERE cat != TRIM(cat) OR subcat != TRIM(subcat) OR maintenance != TRIM(maintenance);

-- Standardization. Expectation: a short list of clean values
SELECT DISTINCT maintenance FROM silver.erp_px_cat_g1v2;
