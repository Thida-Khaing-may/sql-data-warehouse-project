/*
===============================================================================
 Quality Checks : Gold Layer
===============================================================================
 Purpose:
     Validates the star schema:
     - surrogate keys are unique in each dimension
     - every sale connects to a customer and a product (referential integrity)
     - no sale is lost between Silver and Gold

 How to use:
     Run after the Gold views are created and Silver is loaded.
     Every check marked "Expectation: no result" must return NO ROWS.
===============================================================================
*/

USE DataWarehouse;
GO

-- Unique surrogate key in dim_customers. Expectation: no result
SELECT customer_key, COUNT(*) AS duplicate_count
FROM gold.dim_customers
GROUP BY customer_key
HAVING COUNT(*) > 1;

-- Unique surrogate key in dim_products. Expectation: no result
SELECT product_key, COUNT(*) AS duplicate_count
FROM gold.dim_products
GROUP BY product_key
HAVING COUNT(*) > 1;

-- One row per current product. Expectation: no result
SELECT product_number, COUNT(*) AS duplicate_count
FROM gold.dim_products
GROUP BY product_number
HAVING COUNT(*) > 1;

-- Referential integrity: every sale finds its customer and product. Expectation: no result
SELECT f.order_number, f.customer_key, f.product_key
FROM gold.fact_sales f
LEFT JOIN gold.dim_customers c ON c.customer_key = f.customer_key
LEFT JOIN gold.dim_products  p ON p.product_key  = f.product_key
WHERE c.customer_key IS NULL OR p.product_key IS NULL;

-- No sale lost between Silver and Gold. Expectation: both numbers are equal (60,398)
SELECT
    (SELECT COUNT(*) FROM silver.crm_sales_details) AS silver_sales_lines,
    (SELECT COUNT(*) FROM gold.fact_sales)          AS gold_sales_lines;

-- Gender integration. Expectation: Female, Male, n/a
SELECT DISTINCT gender FROM gold.dim_customers;

-- Products without category. Expectation: no result (CO_PE products show 'n/a')
SELECT product_number, product_name
FROM gold.dim_products
WHERE category IS NULL;

-- Row counts. Expectation: 18,484 customers, 295 products, 60,398 sales lines
SELECT
    (SELECT COUNT(*) FROM gold.dim_customers) AS customers,
    (SELECT COUNT(*) FROM gold.dim_products)  AS products,
    (SELECT COUNT(*) FROM gold.fact_sales)    AS sales_lines;
