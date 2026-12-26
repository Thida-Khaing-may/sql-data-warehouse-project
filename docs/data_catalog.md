# Data Catalog: Gold Layer

## Overview
The Gold layer is the business-level representation of the data, built for analytics and reporting.
It is a **star schema** of three views: two **dimensions** (who and what) and one **fact** (the sales events).

---

## 1. gold.dim_customers
- **Purpose:** One row per customer, combining CRM details with the ERP birthdate, gender and country.
- **Rows:** 18,484

| Column Name | Data Type | Description | Example |
|---|---|---|---|
| customer_key | INT | Surrogate key created in the warehouse; used to join `fact_sales`. | 1 |
| customer_id | INT | Customer id from the CRM. | 11000 |
| customer_number | NVARCHAR(50) | Customer business key from the CRM; matches the ERP ids after cleaning. | AW00011000 |
| first_name | NVARCHAR(50) | First name, trimmed. | Jon |
| last_name | NVARCHAR(50) | Last name, trimmed. | Yang |
| country | NVARCHAR(50) | Country from the ERP, standardized (`DE` → Germany, `US`/`USA` → United States); `n/a` if unknown. | Australia |
| marital_status | NVARCHAR(50) | Married, Single or `n/a`. | Married |
| gender | NVARCHAR(50) | Female, Male or `n/a`. The CRM value is used first; the ERP value only when the CRM has none. | Male |
| birthdate | DATE | Birthdate from the ERP; NULL when it was in the future or more than 100 years ago. | 1971-10-06 |
| create_date | DATE | Date the customer was created in the CRM. | 2025-10-06 |

---

## 2. gold.dim_products
- **Purpose:** One row per product (current version only), with its category from the ERP.
- **Rows:** 295

| Column Name | Data Type | Description | Example |
|---|---|---|---|
| product_key | INT | Surrogate key created in the warehouse; used to join `fact_sales`. | 1 |
| product_id | INT | Product id from the CRM. | 210 |
| product_number | NVARCHAR(50) | Product business key; matches the product key in the sales data. | FR-R92B-58 |
| product_name | NVARCHAR(50) | Product name. | HL Road Frame - Black- 58 |
| category_id | NVARCHAR(50) | Category id taken from the first part of the CRM product key. | CO_RF |
| category | NVARCHAR(50) | Top-level category (Bikes, Components, Clothing, Accessories); `n/a` if unknown. | Components |
| subcategory | NVARCHAR(50) | More detailed classification inside the category. | Road Frames |
| maintenance | NVARCHAR(50) | Whether the product needs maintenance: Yes / No / `n/a`. | Yes |
| cost | INT | Base cost of the product; 0 when missing in the source. | 0 |
| product_line | NVARCHAR(50) | Mountain, Road, Touring, Other Sales or `n/a`. | Road |
| start_date | DATE | Date this product version became valid. | 2003-07-01 |

---

## 3. gold.fact_sales
- **Purpose:** One row per order line, linked to the customer and product dimensions.
- **Rows:** 60,398

| Column Name | Data Type | Description | Example |
|---|---|---|---|
| order_number | NVARCHAR(50) | Sales order number. One order can have several lines (products). | SO43697 |
| product_key | INT | Link to `gold.dim_products.product_key`. | 20 |
| customer_key | INT | Link to `gold.dim_customers.customer_key`. | 10769 |
| order_date | DATE | Date the order was placed; NULL when it was invalid in the source (19 lines). | 2010-12-29 |
| shipping_date | DATE | Date the order was shipped. | 2011-01-05 |
| due_date | DATE | Date payment was due. | 2011-01-10 |
| sales_amount | INT | Value of the line. Always equals quantity × price after cleaning. | 3578 |
| quantity | INT | Number of units ordered. | 1 |
| price | INT | Price per unit. | 3578 |

> Example values are illustrative; key values depend on the load.
