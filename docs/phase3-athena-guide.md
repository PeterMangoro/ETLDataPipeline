# Phase 3: Analytics & Query Layer (Athena) - Guide

## Overview

Phase 3 sets up Amazon Athena to enable SQL queries on the cleaned Parquet data stored in S3. Athena provides a serverless, interactive query service that makes it easy to analyze data using standard SQL.

## Prerequisites

- Phase 2 completed (ETL pipeline processing data)
- Cleaned Parquet data exists in S3 clean bucket
- Athena query results bucket configured

## Setup Steps

### Step 1: Create Glue Data Catalog Database

```bash
./scripts/create-athena-database.sh
```

This creates the `sales_analytics` database in the Glue Data Catalog.

**Alternative (Manual)**:
```bash
aws glue create-database \
    --database-input '{
        "Name": "sales_analytics",
        "Description": "Sales Analytics Database"
    }'
```

### Step 2: Create Athena External Table

**Option A: Using Athena Query Editor (Recommended)**

1. Go to AWS Athena Console
2. Select `sales_analytics` database
3. Open Query Editor
4. Copy and paste the SQL from `athena/queries/create_tables.sql`
5. Run the CREATE TABLE statement

**Option B: Using AWS CLI**

```bash
# Read the CREATE TABLE SQL
SQL=$(cat athena/queries/create_tables.sql | grep -A 100 "CREATE EXTERNAL TABLE")

# Execute in Athena
aws athena start-query-execution \
    --query-string "$SQL" \
    --query-execution-context Database=sales_analytics \
    --result-configuration OutputLocation=s3://sales-athena-results-{id}/query-results/
```

**Important**: Update the `LOCATION` in the CREATE TABLE statement to match your S3 clean bucket name.

### Step 3: Verify Table Creation

In Athena Query Editor:

```sql
USE sales_analytics;
SHOW TABLES;
DESCRIBE cleaned_sales;
```

### Step 4: Test Queries

Run sample queries from `athena/queries/analytics_queries.sql`:

**Quick Test Query**:
```sql
SELECT COUNT(*) as total_records
FROM cleaned_sales
WHERE status = 'completed';
```

## Key Features

### Partition Projection

The table uses **partition projection** instead of traditional partitions. This means:
- ✅ No need to run `MSCK REPAIR TABLE`
- ✅ Faster query planning
- ✅ Automatic partition discovery
- ✅ Better performance for date-range queries

### Query Examples

#### 1. Total Revenue by Month
```sql
SELECT 
    year,
    month,
    SUM(net_amount) as total_revenue,
    COUNT(DISTINCT order_id) as total_orders
FROM cleaned_sales
WHERE status = 'completed'
GROUP BY year, month
ORDER BY year DESC, month DESC;
```

#### 2. Top Products
```sql
SELECT 
    product_name,
    SUM(net_amount) as total_revenue,
    SUM(quantity) as total_sold
FROM cleaned_sales
WHERE status = 'completed'
GROUP BY product_name
ORDER BY total_revenue DESC
LIMIT 10;
```

#### 3. Regional Analysis
```sql
SELECT 
    region,
    SUM(net_amount) as revenue,
    COUNT(DISTINCT customer_id) as customers
FROM cleaned_sales
WHERE status = 'completed'
GROUP BY region
ORDER BY revenue DESC;
```

## Cost Optimization

### Athena Pricing
- **Data Scanned**: $5 per TB scanned
- **Free Tier**: First 10GB scanned per month free

### Optimization Tips

1. **Use Partition Filters**: Always filter by year/month/day when possible
   ```sql
   WHERE year = 2025 AND month = 12
   ```

2. **Select Specific Columns**: Don't use `SELECT *`
   ```sql
   SELECT order_id, net_amount, order_date
   -- Instead of: SELECT *
   ```

3. **Use LIMIT**: Limit result sets
   ```sql
   SELECT ... LIMIT 100
   ```

4. **Filter Early**: Apply WHERE clauses before JOINs
   ```sql
   WHERE status = 'completed' AND year = 2025
   ```

5. **Use Columnar Formats**: Parquet (already using) is more efficient than CSV

## Query Performance

### Monitor Query Performance

1. **Check Query Execution**:
   ```bash
   aws athena get-query-execution --query-execution-id <id>
   ```

2. **View Query History** in Athena Console

3. **Check Data Scanned**: Look for "Data Scanned" metric

### Performance Metrics

- **Query Planning Time**: Should be < 1 second with partition projection
- **Data Scanned**: Minimize with proper filters
- **Execution Time**: Depends on data volume and query complexity

## Troubleshooting

### Table Not Found

**Problem**: `Table 'cleaned_sales' not found`

**Solutions**:
1. Verify database is selected: `USE sales_analytics;`
2. Check table exists: `SHOW TABLES;`
3. Verify CREATE TABLE statement executed successfully

### No Data Returned

**Problem**: Query returns 0 rows

**Solutions**:
1. Check if data exists in S3:
   ```bash
   aws s3 ls s3://sales-clean-data-{id}/clean/sales/ --recursive
   ```
2. Verify partition projection date ranges match your data
3. Check WHERE clause filters
4. Verify data was processed by Glue ETL job

### Partition Projection Issues

**Problem**: Partition projection not working

**Solutions**:
1. Verify TBLPROPERTIES in CREATE TABLE statement
2. Check date ranges in projection configuration
3. Ensure S3 path structure matches: `year=YYYY/month=MM/day=DD/`

### Access Denied Errors

**Problem**: `Access Denied` when querying

**Solutions**:
1. Check IAM permissions for Athena
2. Verify S3 bucket policies allow Athena access
3. Ensure Athena results bucket is accessible

## Testing Checklist

After setup, verify:

- [ ] Database `sales_analytics` created
- [ ] Table `cleaned_sales` created
- [ ] Table shows correct schema
- [ ] Sample query returns data
- [ ] Partition projection working (no MSCK REPAIR needed)
- [ ] Queries execute successfully
- [ ] Query results saved to results bucket

## Integration with Other Services

### QuickSight (Phase 6)
- Athena can be used as a data source in QuickSight
- Direct connection to `sales_analytics` database
- No data movement required

### API Gateway (Future)
- Lambda functions can query Athena
- Use Athena API to run queries programmatically
- Return results via REST API

## Next Steps

After Phase 3 is complete:

1. ✅ Verify queries return correct results
2. ✅ Test query performance
3. ✅ Document any custom queries needed
4. ➡️ Proceed to **Phase 4: Frontend Development (Nuxt 4)**

## Files Created

- `athena/queries/create_tables.sql` - Database and table creation
- `athena/queries/analytics_queries.sql` - Sample analytics queries
- `scripts/create-athena-database.sh` - Database creation script
- `scripts/run-athena-query.sh` - Query execution script

