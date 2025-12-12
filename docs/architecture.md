# System Architecture Documentation

## Overview

The E-Commerce Sales Analytics Pipeline is a serverless data processing system built on AWS that ingests, cleans, transforms, and visualizes sales data using modern cloud technologies.

## High-Level Architecture

```
┌─────────────────┐
│   Data Source   │
│   (CSV Files)   │
└────────┬────────┘
         │
         ▼
┌─────────────────┐
│   S3 Raw Layer  │
│  (raw/sales/)   │
└────────┬────────┘
         │
         │ (S3 Event Notification)
         ▼
┌─────────────────┐
│  Lambda Trigger │
│   (Start ETL)   │
└────────┬────────┘
         │
         ▼
┌─────────────────┐
│   AWS Glue ETL  │
│  (Data Cleaning)│
└────────┬────────┘
         │
         ▼
┌─────────────────┐
│ S3 Clean Layer  │
│ (Parquet Files) │
└────────┬────────┘
         │
         ├─────────────────┐
         │                 │
         ▼                 ▼
┌─────────────────┐  ┌──────────────┐
│  Amazon Athena  │  │  QuickSight  │
│   (SQL Queries) │  │  Dashboards  │
└────────┬────────┘  └──────────────┘
         │
         │ (API Gateway - Future)
         ▼
┌─────────────────┐
│  API Gateway    │
│  (REST API)     │
└────────┬────────┘
         │
         ▼
┌─────────────────┐
│   CloudFront    │◄─── HTTPS URL
│  (CDN + HTTPS)  │    (Public Access)
└────────┬────────┘
         │
         ▼
┌─────────────────┐
│  S3 Dashboard   │
│  (Nuxt 4 SPA)   │
└─────────────────┘
```

## Component Details

### 1. Data Ingestion Layer

**S3 Raw Bucket** (`sales-raw-data-{id}`)
- **Purpose**: Store incoming CSV files
- **Structure**: `raw/sales/sales_data_{timestamp}.csv`
- **Format**: CSV with headers
- **Features**:
  - Versioning enabled
  - Event notifications configured
  - Private access (no public read)

**Lambda: Data Generator**
- **Function**: `sales-data-generator`
- **Purpose**: Generate sample sales CSV data
- **Trigger**: Manual invocation or scheduled
- **Output**: CSV files uploaded to S3 raw bucket
- **Features**:
  - Configurable record count
  - Includes data quality issues for ETL demonstration
  - Timestamped file names

### 2. ETL Processing Layer

**S3 Event Notification**
- **Trigger**: New CSV file uploaded to `raw/sales/`
- **Action**: Invoke Lambda function
- **Configuration**: S3 bucket notification

**Lambda: Glue Trigger**
- **Function**: `sales-glue-trigger`
- **Purpose**: Start Glue ETL job when CSV uploaded
- **Trigger**: S3 event notification
- **Actions**:
  - Extract S3 bucket and key from event
  - Start Glue job with parameters
  - Handle errors and logging

**AWS Glue ETL Job**
- **Job Name**: `sales-etl-job`
- **Purpose**: Clean and transform sales data
- **Script Location**: `s3://sales-glue-scripts-{id}/scripts/etl_sales_data.py`
- **Processing Steps**:
  1. Read CSV from S3 raw layer
  2. Remove records with missing critical fields
  3. Standardize text fields (trim, case normalization)
  4. Fix missing prices and amounts
  5. Validate and filter invalid dates
  6. Extract date components (year, month, day)
  7. Calculate derived fields (discount_amount, net_amount)
  8. Write cleaned data as Parquet to S3 clean layer
- **Output Format**: Parquet (Snappy compression)
- **Partitioning**: By year/month/day
- **Features**:
  - Job bookmarks enabled (incremental processing)
  - CloudWatch logging enabled
  - Metrics enabled

### 3. Data Storage Layer

**S3 Clean Bucket** (`sales-clean-data-{id}`)
- **Purpose**: Store processed Parquet files
- **Structure**: `clean/sales/year={YYYY}/month={MM}/day={DD}/`
- **Format**: Parquet with Snappy compression
- **Features**:
  - Partitioned by date for efficient querying
  - Versioning enabled
  - Private access

**S3 Dashboard Bucket** (`sales-dashboard-{id}`)
- **Purpose**: Host Nuxt 4 static frontend
- **Structure**: Root level (SPA structure)
- **Format**: HTML, CSS, JavaScript
- **Features**:
  - Static website hosting enabled
  - Public read access (for CloudFront)
  - CORS configured

### 4. Analytics Layer

**Glue Data Catalog**
- **Database**: `sales_analytics`
- **Purpose**: Metadata catalog for Athena
- **Location**: `s3://sales-clean-data-{id}/clean/sales/`

**Amazon Athena**
- **Purpose**: SQL queries on cleaned Parquet data
- **Table**: `cleaned_sales`
- **Features**:
  - Partition projection (no MSCK REPAIR needed)
  - Serverless (pay per query)
  - Direct S3 access
- **Query Results**: Stored in `s3://sales-athena-results-{id}/query-results/`

**Amazon QuickSight**
- **Purpose**: Interactive dashboards and visualizations
- **Data Source**: Athena (`sales_analytics.cleaned_sales`)
- **Features**:
  - Real-time data connection
  - Interactive filters
  - Multiple visualization types
  - Sharing and collaboration

### 5. Frontend Layer

**Nuxt 4 Application**
- **Framework**: Nuxt 4 with Vue 3
- **UI Library**: Nuxt UI (Tailwind CSS)
- **Charts**: Chart.js with vue-chartjs
- **Features**:
  - Static site generation (SSG)
  - Dark theme support
  - Responsive design
  - Auto-refresh (5-minute interval)
  - Mock data fallback

**Components**:
- `StatsCard.vue` - Key metrics display
- `RevenueChart.vue` - Revenue trends (line chart)
- `ProductChart.vue` - Top products (bar chart)
- `RegionChart.vue` - Regional sales (doughnut chart)
- `CategoryChart.vue` - Category performance (bar chart)
- `LoadingSpinner.vue` - Loading state

### 6. Content Delivery Layer

**Amazon CloudFront**
- **Distribution ID**: `E3MGN0JOK5KO9G`
- **Domain**: `d1du5nvx9lhzdt.cloudfront.net`
- **Purpose**: CDN with HTTPS for dashboard
- **Features**:
  - HTTPS only (HTTP → HTTPS redirect)
  - Global edge locations
  - Compression enabled
  - Custom error pages (404 → index.html for SPA)
  - Cache optimization

## Data Flow

### End-to-End Flow

1. **Data Generation**
   ```
   Lambda (sales-data-generator) 
   → Generates CSV 
   → Uploads to S3 raw bucket
   ```

2. **Event Trigger**
   ```
   S3 Event Notification 
   → Triggers Lambda (sales-glue-trigger)
   → Lambda starts Glue job
   ```

3. **ETL Processing**
   ```
   Glue ETL Job 
   → Reads CSV from S3 raw
   → Cleans and transforms data
   → Writes Parquet to S3 clean (partitioned)
   ```

4. **Analytics**
   ```
   Athena Queries 
   → Query Parquet files in S3 clean
   → Return results
   → QuickSight visualizes results
   ```

5. **Frontend**
   ```
   Nuxt 4 Dashboard 
   → Served via CloudFront
   → Fetches data from API (or uses mock)
   → Displays visualizations
   ```

## AWS Services Integration

### Service Interactions

- **S3 ↔ Lambda**: Event notifications trigger Lambda
- **Lambda ↔ Glue**: Lambda starts Glue jobs via API
- **Glue ↔ S3**: Glue reads/writes to S3 buckets
- **Athena ↔ S3**: Athena queries Parquet files directly
- **Athena ↔ Glue Catalog**: Athena uses Glue catalog for metadata
- **QuickSight ↔ Athena**: QuickSight queries Athena as data source
- **CloudFront ↔ S3**: CloudFront serves static files from S3

### IAM Roles and Permissions

**Lambda Execution Role**
- S3 read/write access (raw and clean buckets)
- Glue start job permission
- CloudWatch Logs write access

**Glue Service Role**
- S3 read/write access (all relevant buckets)
- Glue catalog read/write access
- CloudWatch Logs write access

**Athena**
- S3 read access (clean bucket and results bucket)
- Glue catalog read access

**CloudFront**
- S3 read access (dashboard bucket)
- Public read via bucket policy

## Performance Optimizations

1. **Parquet Format**: Columnar storage for efficient queries
2. **Partitioning**: Date-based partitioning reduces data scanned
3. **Partition Projection**: Eliminates need for MSCK REPAIR TABLE
4. **CloudFront Caching**: Reduces latency for dashboard access
5. **SPICE** (QuickSight): In-memory caching for faster dashboards
6. **Job Bookmarks**: Glue processes only new data

## Security

1. **S3 Buckets**: Private by default, public only for dashboard
2. **IAM Roles**: Least privilege principle
3. **HTTPS**: CloudFront enforces HTTPS
4. **CORS**: Configured for dashboard bucket
5. **Access Control**: QuickSight user permissions

## Scalability

- **Serverless**: All services scale automatically
- **Partitioning**: Enables parallel processing
- **CDN**: CloudFront handles global traffic
- **On-Demand**: Pay only for what you use

## Cost Optimization

- **Free Tier**: Leverages AWS free tier where possible
- **Data Format**: Parquet reduces storage costs
- **Query Optimization**: Partition filters reduce Athena costs
- **Caching**: CloudFront and SPICE reduce data transfer costs

## Monitoring and Logging

- **CloudWatch Logs**: Lambda and Glue logs
- **CloudWatch Metrics**: Glue job metrics
- **Athena Query History**: Track query performance
- **QuickSight Usage**: Monitor dashboard access

## Disaster Recovery

- **S3 Versioning**: Enabled on all buckets
- **Cross-Region Replication**: Can be configured
- **Backup**: S3 provides 99.999999999% durability

## Future Enhancements

1. **API Gateway**: REST API for frontend data access
2. **Lambda API**: Query Athena programmatically
3. **Real-time Processing**: Kinesis for streaming data
4. **Machine Learning**: SageMaker for predictions
5. **Alerting**: SNS notifications for anomalies

