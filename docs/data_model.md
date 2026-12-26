# Data Model: Gold Layer (Star Schema)

One fact table in the middle, linked to two dimensions by surrogate keys.
GitHub draws the diagram below automatically.

```mermaid
erDiagram
    dim_customers ||--o{ fact_sales : "customer_key"
    dim_products  ||--o{ fact_sales : "product_key"

    dim_customers {
        int customer_key PK
        int customer_id
        string customer_number
        string first_name
        string last_name
        string country
        string marital_status
        string gender
        date birthdate
        date create_date
    }

    dim_products {
        int product_key PK
        int product_id
        string product_number
        string product_name
        string category_id
        string category
        string subcategory
        string maintenance
        int cost
        string product_line
        date start_date
    }

    fact_sales {
        string order_number
        int product_key FK
        int customer_key FK
        date order_date
        date shipping_date
        date due_date
        int sales_amount
        int quantity
        int price
    }
```

## Why a star schema?

- **Simple joins:** every analysis is the fact table plus one or two dimensions.
- **Facts vs dimensions:** a fact is an event with numbers (an order line); dimensions describe it (who bought, what was bought).
- **Surrogate keys:** `customer_key` and `product_key` are created in the warehouse, so the model does not depend on the source systems' ids.

**Business rule in the model:** `sales_amount = quantity × price`.

## How the sources connect (integration)

| From | Key | To | Key | Transformation needed |
|---|---|---|---|---|
| CRM sales | `sls_cust_id` | CRM customers | `cst_id` | none |
| CRM sales | `sls_prd_key` | CRM products | `prd_key` | product key = source key from character 7 |
| CRM customers | `cst_key` | ERP customers | `cid` | remove the `NAS` prefix |
| CRM customers | `cst_key` | ERP locations | `cid` | remove `-` |
| CRM products | `cat_id` | ERP categories | `id` | first 5 characters of the key, `-` → `_` |

Diagrams: [`data_integration_model.drawio`](data_integration_model.drawio) ·
[`data_flow_bronze.drawio`](data_flow_bronze.drawio) · [`data_flow_silver.drawio`](data_flow_silver.drawio)
