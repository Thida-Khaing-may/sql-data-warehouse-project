/*
===============================================================================
Data Quality Report: Logging Checks into a Table
===============================================================================
Script Purpose:
    Instead of only looking at check results on screen, this script stores the
    result of every data quality check in a report table, with a timestamp.
    This creates a history of data quality over time.

    It creates:
    - Table:     dq.quality_report      (one row per check, per run)
    - Procedure: dq.run_quality_checks  (runs all checks and logs the results)

Usage:
    EXEC dq.run_quality_checks;
    SELECT * FROM dq.quality_report ORDER BY check_time DESC;

Expectation:
    issue_count = 0 for every check -> status 'PASS'.
===============================================================================
*/

USE DataWarehouse;
GO

-- A separate schema for data quality objects
IF NOT EXISTS (SELECT 1 FROM sys.schemas WHERE name = 'dq')
    EXEC('CREATE SCHEMA dq');
GO

-- Report table
IF OBJECT_ID('dq.quality_report', 'U') IS NOT NULL
    DROP TABLE dq.quality_report;
GO

CREATE TABLE dq.quality_report (
    check_id      INT IDENTITY(1,1) PRIMARY KEY,
    check_time    DATETIME2    DEFAULT GETDATE(),
    layer_name    NVARCHAR(20),
    table_name    NVARCHAR(100),
    check_name    NVARCHAR(200),
    issue_count   INT,
    status        AS (CASE WHEN issue_count = 0 THEN 'PASS' ELSE 'FAIL' END)   -- computed column
);
GO

-- Procedure that runs the checks and logs the results
CREATE OR ALTER PROCEDURE dq.run_quality_checks
AS
BEGIN
    SET NOCOUNT ON;
    BEGIN TRY
        PRINT '>> Running data quality checks...';

        -- Silver: duplicate or NULL customer IDs
        INSERT INTO dq.quality_report (layer_name, table_name, check_name, issue_count)
        SELECT 'silver', 'crm_cust_info', 'Duplicate or NULL cst_id', COUNT(*)
        FROM (
            SELECT cst_id FROM silver.crm_cust_info
            GROUP BY cst_id
            HAVING COUNT(*) > 1 OR cst_id IS NULL
        ) t;

        -- Silver: unwanted spaces in first names
        INSERT INTO dq.quality_report (layer_name, table_name, check_name, issue_count)
        SELECT 'silver', 'crm_cust_info', 'Unwanted spaces in cst_firstname', COUNT(*)
        FROM silver.crm_cust_info
        WHERE cst_firstname != TRIM(cst_firstname);

        -- Silver: product cost negative or NULL
        INSERT INTO dq.quality_report (layer_name, table_name, check_name, issue_count)
        SELECT 'silver', 'crm_prd_info', 'Negative or NULL prd_cost', COUNT(*)
        FROM silver.crm_prd_info
        WHERE prd_cost < 0 OR prd_cost IS NULL;

        -- Silver: order date after ship date
        INSERT INTO dq.quality_report (layer_name, table_name, check_name, issue_count)
        SELECT 'silver', 'crm_sales_details', 'Order date after ship date', COUNT(*)
        FROM silver.crm_sales_details
        WHERE sls_order_dt > sls_ship_dt;

        -- Silver: sales != quantity * price
        INSERT INTO dq.quality_report (layer_name, table_name, check_name, issue_count)
        SELECT 'silver', 'crm_sales_details', 'Sales does not equal quantity x price', COUNT(*)
        FROM silver.crm_sales_details
        WHERE sls_sales != sls_quantity * sls_price
           OR sls_sales IS NULL OR sls_quantity IS NULL OR sls_price IS NULL;

        -- Gold: duplicate customer keys
        INSERT INTO dq.quality_report (layer_name, table_name, check_name, issue_count)
        SELECT 'gold', 'dim_customers', 'Duplicate customer_key', COUNT(*)
        FROM (
            SELECT customer_key FROM gold.dim_customers
            GROUP BY customer_key HAVING COUNT(*) > 1
        ) t;

        -- Gold: fact rows without a matching dimension (referential integrity)
        INSERT INTO dq.quality_report (layer_name, table_name, check_name, issue_count)
        SELECT 'gold', 'fact_sales', 'Fact rows missing customer or product', COUNT(*)
        FROM gold.fact_sales f
        LEFT JOIN gold.dim_customers c ON f.customer_key = c.customer_key
        LEFT JOIN gold.dim_products  p ON f.product_key  = p.product_key
        WHERE c.customer_key IS NULL OR p.product_key IS NULL;

        PRINT '>> Checks finished. Summary of this run:';

        SELECT layer_name, table_name, check_name, issue_count, status
        FROM dq.quality_report
        WHERE check_time >= DATEADD(minute, -1, GETDATE())
        ORDER BY status, layer_name;
    END TRY
    BEGIN CATCH
        PRINT 'Error while running quality checks: ' + ERROR_MESSAGE();
    END CATCH
END;
GO
