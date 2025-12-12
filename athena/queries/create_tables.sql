-- Phase 3: Create Athena Database and Tables
-- This script creates the Glue Data Catalog database and external table for cleaned sales data

-- Step 1: Create Glue Database (if not exists)
-- Note: Run this in AWS Glue Console or via AWS CLI
-- aws glue create-database --database-input Name=sales_analytics,Description="Sales Analytics Database"

-- Step 2: Create External Table for Cleaned Sales Data
-- This table uses partition projection for better performance
-- Partition projection eliminates the need to run MSCK REPAIR TABLE

CREATE DATABASE IF NOT EXISTS sales_analytics
COMMENT 'Sales Analytics Database for E-Commerce Data Pipeline';

USE sales_analytics;

-- Drop table if exists (for testing/recreation)
DROP TABLE IF EXISTS cleaned_sales;

-- Create external table pointing to cleaned Parquet data in S3
CREATE EXTERNAL TABLE IF NOT EXISTS cleaned_sales (
    order_id string,
    customer_id string,
    customer_name string,
    product_id string,
    product_name string,
    category string,
    quantity int,
    unit_price double,
    total_amount double,
    discount double,
    discount_amount double,
    net_amount double,
    order_date date,
    region string,
    status string
)
PARTITIONED BY (
    year int,
    month int,
    day int
)
STORED AS PARQUET
LOCATION 's3://sales-clean-data-themad-1765463319/clean/sales/'
-- NOTE: Update the bucket name above to match your S3_CLEAN_BUCKET from .env.created
TBLPROPERTIES (
    -- Partition projection configuration
    -- This eliminates the need for MSCK REPAIR TABLE
    'projection.enabled'='true',
    'projection.year.type'='integer',
    'projection.year.range'='2023,2026',
    'projection.year.interval'='1',
    'projection.month.type'='integer',
    'projection.month.range'='1,12',
    'projection.month.interval'='1',
    'projection.day.type'='integer',
    'projection.day.range'='1,31',
    'projection.day.interval'='1',
    -- Storage location template for partition projection
    'storage.location.template'='s3://sales-clean-data-themad-1765463319/clean/sales/year=${year}/month=${month}/day=${day}/',
    -- Table properties
    'parquet.compress'='SNAPPY',
    'classification'='parquet',
    'typeOfData'='file'
);

-- Verify table creation
-- DESCRIBE cleaned_sales;
-- SHOW PARTITIONS cleaned_sales;

-- Note: With partition projection enabled, you don't need to run MSCK REPAIR TABLE
-- The partitions are automatically discovered based on the projection configuration

