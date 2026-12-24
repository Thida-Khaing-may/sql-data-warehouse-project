/*
===============================================================================
 Stored Procedure : silver.load_silver
 Layer            : Silver (Bronze -> Silver)
===============================================================================
 Purpose:
     Cleans the raw Bronze data and loads it into the Silver tables.

 What it does, for each of the six tables:
     1. Empties the Silver table (TRUNCATE), so data is never loaded twice.
     2. Inserts the cleaned rows from Bronze (INSERT ... SELECT).
     3. Prints the load time of each table and of the whole batch.
     If an error happens, it prints the error message, number and state.

 Cleaning rules (details and row counts in docs/data_quality_findings.md):
     crm_cust_info      remove rows without an id; keep the newest record per
                        customer; trim names; decode M/S and M/F codes
     crm_prd_info       split the key into cat_id + prd_key; missing cost -> 0;
                        decode product line; rebuild end dates with LEAD()
     crm_sales_details  number dates (20101229) -> real dates, invalid -> NULL;
                        repair sales and price so that sales = quantity x price
     erp_cust_az12      remove 'NAS' prefix; birthdates in the future or more
                        than 100 years ago -> NULL; standardize gender
     erp_loc_a101       remove '-' from the id; standardize country names
     erp_px_cat_g1v2    already clean; text trimmed as a safety step

 Parameters:
     None.

 Usage:
     EXEC silver.load_silver;     -- run after EXEC bronze.load_bronze;
===============================================================================
*/


USE DataWarehouse;
GO

CREATE OR ALTER PROCEDURE silver.load_silver AS
BEGIN
    DECLARE @start_time DATETIME, @end_time DATETIME,
            @batch_start_time DATETIME, @batch_end_time DATETIME;

    BEGIN TRY
        SET @batch_start_time = GETDATE();
        PRINT '==================================================';
        PRINT 'Loading Silver Layer';
        PRINT '==================================================';

        PRINT '--------------------------------------------------';
        PRINT 'Loading CRM Tables';
        PRINT '--------------------------------------------------';

        -- ------------------------------------------------------------------
        -- 1. crm_cust_info
        -- ------------------------------------------------------------------
        SET @start_time = GETDATE();
        PRINT '>> Truncating Table: silver.crm_cust_info';
        TRUNCATE TABLE silver.crm_cust_info;

        PRINT '>> Inserting Data Into: silver.crm_cust_info';
        INSERT INTO silver.crm_cust_info (
            cst_id,
            cst_key,
            cst_firstname,
            cst_lastname,
            cst_marital_status,
            cst_gndr,
            cst_create_date
        )
        SELECT
            cst_id,
            TRIM(cst_key),
            TRIM(cst_firstname) AS cst_firstname,
            TRIM(cst_lastname)  AS cst_lastname,
            CASE WHEN UPPER(TRIM(cst_marital_status)) = 'S' THEN 'Single'
                 WHEN UPPER(TRIM(cst_marital_status)) = 'M' THEN 'Married'
                 ELSE 'n/a'
            END AS cst_marital_status,
            CASE WHEN UPPER(TRIM(cst_gndr)) = 'F' THEN 'Female'
                 WHEN UPPER(TRIM(cst_gndr)) = 'M' THEN 'Male'
                 ELSE 'n/a'
            END AS cst_gndr,
            cst_create_date
        FROM (
            SELECT *,
                   ROW_NUMBER() OVER (PARTITION BY cst_id ORDER BY cst_create_date DESC) AS flag_last
            FROM bronze.crm_cust_info
            WHERE cst_id IS NOT NULL             -- rows without an id cannot be used
        ) t
        WHERE flag_last = 1;                     -- keep the newest record per customer

        SET @end_time = GETDATE();
        PRINT '>> Load Duration: ' + CAST(DATEDIFF(SECOND, @start_time, @end_time) AS NVARCHAR) + ' seconds';
        PRINT '>> -----------------------------';

        -- ------------------------------------------------------------------
        -- 2. crm_prd_info
        -- ------------------------------------------------------------------
        SET @start_time = GETDATE();
        PRINT '>> Truncating Table: silver.crm_prd_info';
        TRUNCATE TABLE silver.crm_prd_info;

        PRINT '>> Inserting Data Into: silver.crm_prd_info';
        INSERT INTO silver.crm_prd_info (
            prd_id,
            cat_id,
            prd_key,
            prd_nm,
            prd_cost,
            prd_line,
            prd_start_dt,
            prd_end_dt
        )
        SELECT
            prd_id,
            REPLACE(SUBSTRING(prd_key, 1, 5), '-', '_')      AS cat_id,   -- 'CO-RF-FR-R92B-58' -> 'CO_RF'
            SUBSTRING(prd_key, 7, LEN(prd_key))              AS prd_key,  -- 'CO-RF-FR-R92B-58' -> 'FR-R92B-58'
            TRIM(prd_nm)                                     AS prd_nm,
            ISNULL(prd_cost, 0)                              AS prd_cost,
            CASE UPPER(TRIM(prd_line))
                 WHEN 'M' THEN 'Mountain'
                 WHEN 'R' THEN 'Road'
                 WHEN 'S' THEN 'Other Sales'
                 WHEN 'T' THEN 'Touring'
                 ELSE 'n/a'
            END  AS prd_line,
            CAST(prd_start_dt AS DATE) AS prd_start_dt,
            -- The source end dates are wrong (many end before they start).
            -- A version ends one day before the next version of the same product starts.
            CAST(DATEADD(DAY, -1,
                 LEAD(prd_start_dt) OVER (PARTITION BY prd_key ORDER BY prd_start_dt)) AS DATE) AS prd_end_dt
        FROM bronze.crm_prd_info;

        SET @end_time = GETDATE();
        PRINT '>> Load Duration: ' + CAST(DATEDIFF(SECOND, @start_time, @end_time) AS NVARCHAR) + ' seconds';
        PRINT '>> -----------------------------';

        -- ------------------------------------------------------------------
        -- 3. crm_sales_details
        -- ------------------------------------------------------------------
        SET @start_time = GETDATE();
        PRINT '>> Truncating Table: silver.crm_sales_details';
        TRUNCATE TABLE silver.crm_sales_details;

        PRINT '>> Inserting Data Into: silver.crm_sales_details';
        INSERT INTO silver.crm_sales_details (
            sls_ord_num,
            sls_prd_key,
            sls_cust_id,
            sls_order_dt,
            sls_ship_dt,
            sls_due_dt,
            sls_sales,
            sls_quantity,
            sls_price
        )
        SELECT
            sls_ord_num,
            sls_prd_key,
            sls_cust_id,
            -- A valid number-date has exactly 8 digits (yyyymmdd); 0 or other lengths -> NULL
            CASE WHEN sls_order_dt = 0 OR LEN(sls_order_dt) != 8 THEN NULL
                 ELSE CAST(CAST(sls_order_dt AS VARCHAR) AS DATE)
            END                                              AS sls_order_dt,
            CASE WHEN sls_ship_dt = 0 OR LEN(sls_ship_dt) != 8 THEN NULL
                 ELSE CAST(CAST(sls_ship_dt AS VARCHAR) AS DATE)
            END                                              AS sls_ship_dt,
            CASE WHEN sls_due_dt = 0 OR LEN(sls_due_dt) != 8 THEN NULL
                 ELSE CAST(CAST(sls_due_dt AS VARCHAR) AS DATE)
            END                                              AS sls_due_dt,
            -- Business rule: sales = quantity x price.
            -- Rebuild sales when it is missing, zero/negative, or does not match.
            CASE WHEN sls_sales IS NULL OR sls_sales <= 0
                      OR sls_sales != sls_quantity * ABS(sls_price)
                 THEN sls_quantity * ABS(sls_price)
                 ELSE sls_sales
            END  AS sls_sales,
            sls_quantity,
            -- Price missing or zero/negative -> derive it from sales / quantity
            CASE WHEN sls_price IS NULL OR sls_price <= 0
                 THEN sls_sales / NULLIF(sls_quantity, 0)
                 ELSE sls_price
            END AS sls_price
        FROM bronze.crm_sales_details;

        SET @end_time = GETDATE();
        PRINT '>> Load Duration: ' + CAST(DATEDIFF(SECOND, @start_time, @end_time) AS NVARCHAR) + ' seconds';
        PRINT '>> -----------------------------';

        PRINT '--------------------------------------------------';
        PRINT 'Loading ERP Tables';
        PRINT '--------------------------------------------------';

        -- ------------------------------------------------------------------
        -- 4. erp_cust_az12
        -- ------------------------------------------------------------------
        SET @start_time = GETDATE();
        PRINT '>> Truncating Table: silver.erp_cust_az12';
        TRUNCATE TABLE silver.erp_cust_az12;

        PRINT '>> Inserting Data Into: silver.erp_cust_az12';
        INSERT INTO silver.erp_cust_az12 (
            cid,
            bdate,
            gen
        )
        SELECT
            CASE WHEN cid LIKE 'NAS%' THEN SUBSTRING(cid, 4, LEN(cid))      -- 'NASAW00011000' -> 'AW00011000'
                 ELSE cid
            END  AS cid,
            CASE WHEN bdate > GETDATE() THEN NULL -- born in the future
                 WHEN bdate < DATEADD(YEAR, -100, GETDATE()) THEN NULL      -- older than 100: my own finding
                 ELSE bdate
            END                                              AS bdate,
            CASE WHEN UPPER(TRIM(gen)) IN ('F', 'FEMALE') THEN 'Female'
                 WHEN UPPER(TRIM(gen)) IN ('M', 'MALE')   THEN 'Male'
                 ELSE 'n/a'
            END     AS gen
        FROM bronze.erp_cust_az12;

        SET @end_time = GETDATE();
        PRINT '>> Load Duration: ' + CAST(DATEDIFF(SECOND, @start_time, @end_time) AS NVARCHAR) + ' seconds';
        PRINT '>> -----------------------------';

        -- ------------------------------------------------------------------
        -- 5. erp_loc_a101
        -- ------------------------------------------------------------------
        SET @start_time = GETDATE();
        PRINT '>> Truncating Table: silver.erp_loc_a101';
        TRUNCATE TABLE silver.erp_loc_a101;

        PRINT '>> Inserting Data Into: silver.erp_loc_a101';
        INSERT INTO silver.erp_loc_a101 (
            cid,
            cntry
        )
        SELECT
            REPLACE(cid, '-', '')                            AS cid,      -- 'AW-00011000' -> 'AW00011000'
            CASE WHEN TRIM(cntry) = 'DE'                  THEN 'Germany'
                 WHEN TRIM(cntry) IN ('US', 'USA')        THEN 'United States'
                 WHEN TRIM(cntry) = '' OR cntry IS NULL   THEN 'n/a'
                 ELSE TRIM(cntry)
            END   AS cntry
        FROM bronze.erp_loc_a101;

        SET @end_time = GETDATE();
        PRINT '>> Load Duration: ' + CAST(DATEDIFF(SECOND, @start_time, @end_time) AS NVARCHAR) + ' seconds';
        PRINT '>> -----------------------------';

        -- ------------------------------------------------------------------
        -- 6. erp_px_cat_g1v2
        -- ------------------------------------------------------------------
        SET @start_time = GETDATE();
        PRINT '>> Truncating Table: silver.erp_px_cat_g1v2';
        TRUNCATE TABLE silver.erp_px_cat_g1v2;

        PRINT '>> Inserting Data Into: silver.erp_px_cat_g1v2';
        INSERT INTO silver.erp_px_cat_g1v2 (
            id,
            cat,
            subcat,
            maintenance
        )
        SELECT
            TRIM(id),
            TRIM(cat),
            TRIM(subcat),
            TRIM(maintenance)
        FROM bronze.erp_px_cat_g1v2;

        SET @end_time = GETDATE();
        PRINT '>> Load Duration: ' + CAST(DATEDIFF(SECOND, @start_time, @end_time) AS NVARCHAR) + ' seconds';
        PRINT '>> -----------------------------';

        SET @batch_end_time = GETDATE();
        PRINT '==================================================';
        PRINT 'Loading Silver Layer is Completed';
        PRINT '   - Total Load Duration: ' + CAST(DATEDIFF(SECOND, @batch_start_time, @batch_end_time) AS NVARCHAR) + ' seconds';
        PRINT '==================================================';
    END TRY
    BEGIN CATCH
        PRINT '==================================================';
        PRINT 'ERROR OCCURRED DURING LOADING SILVER LAYER';
        PRINT 'Error Message: ' + ERROR_MESSAGE();
        PRINT 'Error Number: '  + CAST(ERROR_NUMBER() AS NVARCHAR);
        PRINT 'Error State: '   + CAST(ERROR_STATE()  AS NVARCHAR);
        PRINT '==================================================';
    END CATCH
END
GO

