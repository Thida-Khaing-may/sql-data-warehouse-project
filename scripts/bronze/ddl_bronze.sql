/*
===============================================================================
 DDL Script : Create Bronze Tables
 Layer      : Bronze
===============================================================================
 Purpose:
     Creates the six Bronze tables, one for each source CSV file.
     Bronze keeps the data exactly as it arrives, so the columns match the
     CSV header in name AND order (BULK INSERT fills columns by position).

 Re-runnable:
     Each table is dropped first if it already exists, and GO separates the
     statements, so one failure does not stop the rest of the script.

 Source file -> table:
     source_crm/cust_info.csv      -> bronze.crm_cust_info
     source_crm/prd_info.csv       -> bronze.crm_prd_info
     source_crm/sales_details.csv  -> bronze.crm_sales_details
     source_erp/CUST_AZ12.csv      -> bronze.erp_cust_az12
     source_erp/LOC_A101.csv       -> bronze.erp_loc_a101
     source_erp/PX_CAT_G1V2.csv    -> bronze.erp_px_cat_g1v2
===============================================================================
*/

USE DataWarehouse;
GO

-- ============================== CRM ==========================================

IF OBJECT_ID('bronze.crm_cust_info', 'U') IS NOT NULL
    DROP TABLE bronze.crm_cust_info;
GO
CREATE TABLE bronze.crm_cust_info (
    cst_id              INT,
    cst_key             NVARCHAR(50),
    cst_firstname       NVARCHAR(50),
    cst_lastname        NVARCHAR(50),
    cst_marital_status  NVARCHAR(50),
    cst_gndr            NVARCHAR(50),
    cst_create_date     DATE
);
GO

IF OBJECT_ID('bronze.crm_prd_info', 'U') IS NOT NULL
    DROP TABLE bronze.crm_prd_info;
GO
CREATE TABLE bronze.crm_prd_info (
    prd_id        INT,
    prd_key       NVARCHAR(50),
    prd_nm        NVARCHAR(50),
    prd_cost      INT,
    prd_line      NVARCHAR(50),
    prd_start_dt  DATETIME,
    prd_end_dt    DATETIME
);
GO

IF OBJECT_ID('bronze.crm_sales_details', 'U') IS NOT NULL
    DROP TABLE bronze.crm_sales_details;
GO
CREATE TABLE bronze.crm_sales_details (
    sls_ord_num   NVARCHAR(50),
    sls_prd_key   NVARCHAR(50),
    sls_cust_id   INT,
    sls_order_dt  INT,          -- dates arrive as numbers, e.g. 20101229
    sls_ship_dt   INT,
    sls_due_dt    INT,
    sls_sales     INT,
    sls_quantity  INT,
    sls_price     INT
);
GO

-- ============================== ERP ==========================================

IF OBJECT_ID('bronze.erp_cust_az12', 'U') IS NOT NULL
    DROP TABLE bronze.erp_cust_az12;
GO
CREATE TABLE bronze.erp_cust_az12 (
    cid    NVARCHAR(50),
    bdate  DATE,
    gen    NVARCHAR(50)
);
GO

IF OBJECT_ID('bronze.erp_loc_a101', 'U') IS NOT NULL
    DROP TABLE bronze.erp_loc_a101;
GO
CREATE TABLE bronze.erp_loc_a101 (
    cid    NVARCHAR(50),
    cntry  NVARCHAR(50)
);
GO

IF OBJECT_ID('bronze.erp_px_cat_g1v2', 'U') IS NOT NULL
    DROP TABLE bronze.erp_px_cat_g1v2;
GO
CREATE TABLE bronze.erp_px_cat_g1v2 (
    id           NVARCHAR(50),
    cat          NVARCHAR(50),
    subcat       NVARCHAR(50),
    maintenance  NVARCHAR(50)
);
GO
