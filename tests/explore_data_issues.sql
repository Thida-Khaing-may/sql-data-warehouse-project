/*
===============================================================================
Exploration: Hunt for Data Problems Yourself
===============================================================================
Script Purpose:
    The course fixes many data problems. This script helps you look for
    problems ON YOUR OWN, so you can find something extra, fix it in Silver,
    and write about it in the README "Challenges" section.

    Each block is a question to ask the data. Run them on BRONZE (raw data),
    then on SILVER (after cleaning). Anything still wrong in Silver is a
    problem you can fix and document as your own finding.

How to record a finding:
    1. What did you find? (query + number of rows)
    2. Why is it a problem for analysis?
    3. How did you fix it? (the SQL you added to silver.load_silver)
    4. How did you verify the fix? (re-run the check: 0 rows)
===============================================================================
*/

USE DataWarehouse;
GO

/* 1. PROFILE: how many rows, NULLs and distinct values does each column have?
      Change the table and columns to profile others. */
SELECT
    COUNT(*)                                   AS total_rows,
    COUNT(DISTINCT cst_id)                     AS distinct_ids,
    SUM(CASE WHEN cst_firstname IS NULL THEN 1 ELSE 0 END)       AS null_firstname,
    SUM(CASE WHEN cst_lastname  IS NULL THEN 1 ELSE 0 END)       AS null_lastname,
    SUM(CASE WHEN cst_marital_status IS NULL THEN 1 ELSE 0 END)  AS null_marital,
    SUM(CASE WHEN cst_create_date IS NULL THEN 1 ELSE 0 END)     AS null_create_date
FROM silver.crm_cust_info;

/* 2. CATEGORIES: list every distinct value. Look for typos, mixed case,
      abbreviations, 'n/a' vs NULL, etc. */
SELECT cst_marital_status, COUNT(*) AS rows FROM silver.crm_cust_info GROUP BY cst_marital_status;
SELECT cst_gndr,           COUNT(*) AS rows FROM silver.crm_cust_info GROUP BY cst_gndr;
SELECT cntry,              COUNT(*) AS rows FROM silver.erp_loc_a101  GROUP BY cntry ORDER BY rows DESC;
SELECT cat, subcat,        COUNT(*) AS rows FROM silver.erp_px_cat_g1v2 GROUP BY cat, subcat ORDER BY cat, subcat;

/* 3. TEXT: unusual characters, very short or very long names */
SELECT cst_firstname, LEN(cst_firstname) AS len
FROM silver.crm_cust_info
WHERE LEN(cst_firstname) <= 1 OR LEN(cst_firstname) > 30
   OR cst_firstname LIKE '%[0-9]%';               -- names containing digits

SELECT prd_nm FROM silver.crm_prd_info
WHERE prd_nm LIKE '%  %';                         -- double spaces inside the text

/* 4. DATES: impossible or suspicious dates */
SELECT * FROM silver.crm_cust_info WHERE cst_create_date > GETDATE();     -- in the future
SELECT * FROM silver.erp_cust_az12 WHERE bdate < '1924-01-01' OR bdate > GETDATE();
SELECT * FROM silver.crm_sales_details
WHERE sls_ship_dt > sls_due_dt                                            -- shipped after due date?
   OR DATEDIFF(day, sls_order_dt, sls_ship_dt) > 30;                     -- very long shipping?

/* 5. NUMBERS: outliers. Look at min, max, average per product */
SELECT
    sls_prd_key,
    MIN(sls_price) AS min_price, MAX(sls_price) AS max_price, AVG(sls_price) AS avg_price,
    COUNT(*) AS order_lines
FROM silver.crm_sales_details
GROUP BY sls_prd_key
HAVING MIN(sls_price) != MAX(sls_price)          -- same product, different prices?
ORDER BY max_price - min_price DESC;

/* 6. RELATIONSHIPS: keys that do not match between tables */
-- Sales for customers that do not exist
SELECT DISTINCT s.sls_cust_id
FROM silver.crm_sales_details s
LEFT JOIN silver.crm_cust_info c ON s.sls_cust_id = c.cst_id
WHERE c.cst_id IS NULL;

-- CRM customers with no ERP location or birthdate
SELECT c.cst_key
FROM silver.crm_cust_info c
LEFT JOIN silver.erp_loc_a101  l ON c.cst_key = l.cid
LEFT JOIN silver.erp_cust_az12 a ON c.cst_key = a.cid
WHERE l.cid IS NULL OR a.cid IS NULL;

-- Products sold that have no category
SELECT DISTINCT p.prd_key, p.cat_id
FROM silver.crm_prd_info p
LEFT JOIN silver.erp_px_cat_g1v2 c ON p.cat_id = c.id
WHERE c.id IS NULL;

/* 7. CONFLICTS: two sources disagree (CRM gender vs ERP gender) */
SELECT c.cst_key, c.cst_gndr AS crm_gender, a.gen AS erp_gender
FROM silver.crm_cust_info c
JOIN silver.erp_cust_az12 a ON c.cst_key = a.cid
WHERE c.cst_gndr != 'n/a' AND a.gen != 'n/a' AND c.cst_gndr != a.gen;

/*
===============================================================================
My own findings (beyond the course)
===============================================================================
Finding 1: 22 ERP birthdates are more than 100 years ago (oldest: 1916).
           The course only removes future birthdates.
           Fix:   silver.load_silver sets bdate older than 100 years to NULL.
           Check: see "Birthdate older than 100 years" below.

Finding 2: 7 pedal products have category id CO_PE, which does not exist
           in erp_px_cat_g1v2, so their category would be NULL in Gold.
           Fix:   gold.dim_products uses COALESCE(category, 'n/a').
           Check: see "Products with no category" below.
===============================================================================
*/
