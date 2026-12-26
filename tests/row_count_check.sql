/*
===============================================================================
Extension: Row Count Reconciliation (Bronze vs Silver)
===============================================================================
Script Purpose:
    Checks that no data was lost by mistake between the Bronze and Silver layers.
    For each table it compares the number of rows in Bronze and Silver.

    Some differences are EXPECTED, because Silver removes bad rows on purpose:
    - crm_cust_info: duplicate customers and NULL cst_id are removed.
    Every other difference must be investigated.

Usage:
    Run after EXEC silver.load_silver;
    Expectation: difference = 0, except for the expected cases above.
===============================================================================
*/

USE DataWarehouse;
GO

WITH counts AS (
    SELECT 'crm_cust_info' AS table_name,
           (SELECT COUNT(*) FROM bronze.crm_cust_info)  AS bronze_rows,
           (SELECT COUNT(*) FROM silver.crm_cust_info)  AS silver_rows,
           'Duplicates and NULL IDs removed' AS expected_reason
    UNION ALL
    SELECT 'crm_prd_info',
           (SELECT COUNT(*) FROM bronze.crm_prd_info),
           (SELECT COUNT(*) FROM silver.crm_prd_info),
           NULL
    UNION ALL
    SELECT 'crm_sales_details',
           (SELECT COUNT(*) FROM bronze.crm_sales_details),
           (SELECT COUNT(*) FROM silver.crm_sales_details),
           NULL
    UNION ALL
    SELECT 'erp_cust_az12',
           (SELECT COUNT(*) FROM bronze.erp_cust_az12),
           (SELECT COUNT(*) FROM silver.erp_cust_az12),
           NULL
    UNION ALL
    SELECT 'erp_loc_a101',
           (SELECT COUNT(*) FROM bronze.erp_loc_a101),
           (SELECT COUNT(*) FROM silver.erp_loc_a101),
           NULL
    UNION ALL
    SELECT 'erp_px_cat_g1v2',
           (SELECT COUNT(*) FROM bronze.erp_px_cat_g1v2),
           (SELECT COUNT(*) FROM silver.erp_px_cat_g1v2),
           NULL
)
SELECT
    table_name,
    bronze_rows,
    silver_rows,
    bronze_rows - silver_rows AS difference,
    CASE
        WHEN bronze_rows = silver_rows THEN 'OK'
        WHEN expected_reason IS NOT NULL THEN 'EXPECTED: ' + expected_reason
        ELSE 'CHECK THIS TABLE'
    END AS result
FROM counts
ORDER BY table_name;

-- Extra check for crm_cust_info: does the difference match the duplicates + NULLs?
SELECT
    (SELECT COUNT(*) FROM bronze.crm_cust_info)
  - (SELECT COUNT(DISTINCT cst_id) FROM bronze.crm_cust_info WHERE cst_id IS NOT NULL) AS expected_removed,
    (SELECT COUNT(*) FROM bronze.crm_cust_info)
  - (SELECT COUNT(*) FROM silver.crm_cust_info)                                        AS actually_removed;
-- If expected_removed = actually_removed, the cleaning removed exactly the bad rows.
