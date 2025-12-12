# AWS Services Used - Detailed Explanation

## Overview

This project uses 6 core AWS services to build a complete data pipeline and analytics system. Each service was chosen for specific capabilities and cost-effectiveness.

## 1. Amazon S3 (Simple Storage Service)

### Why S3?

S3 provides highly durable, scalable object storage perfect for:
- Storing raw CSV files
- Storing processed Parquet files
- Hosting static websites (Nuxt frontend)
- Storing Glue scripts and Athena query results

### Usage in Project

**Raw Data Bucket** (`sales-raw-data-{id}`)
- Stores incoming CSV files
- Enables event notifications
- Versioning for data recovery

**Clean Data Bucket** (`sales-clean-data-{id}`)
- Stores processed Parquet files
- Partitioned structure for efficient querying
- Long-term data storage

**Dashboard Bucket** (`sales-dashboard-{id}`)
- Hosts Nuxt 4 static frontend
- Serves files via CloudFront
- Public read access configured

**Other Buckets**
- Glue scripts bucket
- Athena results bucket

### Cost
- **Free Tier**: 5GB storage, 20,000 GET requests/month
- **Storage**: $0.023/GB/month after free tier
- **Requests**: Minimal cost for this project size

### Benefits
- 99.999999999% durability
- Virtually unlimited scalability
- Event notifications for automation
- Versioning and lifecycle policies

---

## 2. AWS Lambda

### Why Lambda?

Serverless compute perfect for:
- Event-driven processing
- Small, focused functions
- Automatic scaling
- Pay-per-use pricing

### Usage in Project

**Lambda 1: Data Generator** (`sales-data-generator`)
- **Purpose**: Generate sample sales CSV data
- **Trigger**: Manual invocation
- **Runtime**: Python 3.11
- **Memory**: 256 MB
- **Timeout**: 60 seconds

**Lambda 2: Glue Trigger** (`sales-glue-trigger`)
- **Purpose**: Start Glue ETL job on S3 upload
- **Trigger**: S3 event notification
- **Runtime**: Python 3.11
- **Memory**: 256 MB
- **Timeout**: 60 seconds

### Cost
- **Free Tier**: 1M requests/month, 400,000 GB-seconds compute
- **Pricing**: $0.20 per 1M requests, $0.0000166667 per GB-second
- **Estimated Cost**: < $1/month for this project

### Benefits
- No server management
- Automatic scaling
- Pay only for execution time
- Integrated with many AWS services

---

## 3. AWS Glue

### Why Glue?

Serverless ETL service ideal for:
- Data transformation at scale
- Schema discovery
- Job scheduling
- Spark-based processing

### Usage in Project

**Glue ETL Job** (`sales-etl-job`)
- **Purpose**: Clean and transform sales data
- **Engine**: Apache Spark (Glue 4.0)
- **Workers**: 2 G.1X workers
- **Script**: Python (PySpark)
- **Processing**:
  - Read CSV from S3
  - Clean data (remove nulls, validate)
  - Transform (calculate fields, extract dates)
  - Write Parquet to S3 (partitioned)

### Cost
- **Free Tier**: First 10,000 objects cataloged free
- **DPU Pricing**: $0.44 per DPU-hour
- **This Project**: 2 workers × G.1X = ~$0.88/hour
- **Estimated Cost**: ~$0.03 per job run (2-5 minutes)

### Benefits
- Serverless (no infrastructure)
- Automatic scaling
- Job bookmarks for incremental processing
- Integrated with Glue Data Catalog

---

## 4. Amazon Athena

### Why Athena?

Serverless SQL query service perfect for:
- Querying data in S3
- Ad-hoc analytics
- No infrastructure management
- Pay per query

### Usage in Project

**Database**: `sales_analytics`
**Table**: `cleaned_sales`
- **Data Source**: S3 Parquet files
- **Partitioning**: By year/month/day
- **Partition Projection**: Enabled (no MSCK REPAIR)
- **Queries**: 12+ analytics queries created

### Sample Queries
- Total revenue by month
- Top products by revenue
- Revenue by region
- Category performance
- Order status distribution

### Cost
- **Free Tier**: First 10GB data scanned/month
- **Pricing**: $5 per TB scanned
- **Optimization**: Partition filters reduce data scanned
- **Estimated Cost**: < $1/month for this project

### Benefits
- No infrastructure
- Standard SQL interface
- Direct S3 access
- Fast query results
- Integrated with QuickSight

---

## 5. Amazon CloudFront

### Why CloudFront?

Global CDN essential for:
- Fast content delivery
- HTTPS encryption
- Cost-effective static hosting
- Global reach

### Usage in Project

**Distribution**: `E3MGN0JOK5KO9G`
**Domain**: `d1du5nvx9lhzdt.cloudfront.net`
- **Origin**: S3 dashboard bucket
- **Protocol**: HTTPS only (HTTP redirect)
- **Caching**: 1 day for assets, no cache for HTML
- **Error Pages**: 404 → index.html (SPA routing)
- **Compression**: Enabled

### Cost
- **Free Tier**: First 1TB data transfer out/month
- **Pricing**: $0.085 per GB after free tier
- **Estimated Cost**: Free for this project size

### Benefits
- Global edge locations
- HTTPS by default
- Automatic compression
- DDoS protection
- Cost-effective for static sites

---

## 6. Amazon QuickSight

### Why QuickSight?

Business intelligence service ideal for:
- Interactive dashboards
- Data visualization
- Sharing insights
- No infrastructure needed

### Usage in Project

**Data Source**: Athena (`sales_analytics.cleaned_sales`)
**Dashboards**: 
- Revenue Overview
- Product Performance
- Regional Analysis

**Features**:
- Real-time data connection
- Interactive filters
- Multiple visualization types
- Sharing and collaboration

### Cost
- **Standard Edition**: Free for up to 5 users
- **SPICE**: 10GB free, then $0.25/GB/month
- **Author Users**: First 5 free, then $5/user/month
- **Estimated Cost**: Free for this project

### Benefits
- No infrastructure
- Easy to use
- Real-time data
- Mobile-friendly
- Embedding options

---

## Service Integration Summary

| Service | Primary Use | Integration Points |
|---------|------------|-------------------|
| **S3** | Data storage | → Lambda (events), → Glue (read/write), → Athena (query), → CloudFront (origin) |
| **Lambda** | Event processing | ← S3 (events), → Glue (start job) |
| **Glue** | ETL processing | ← Lambda (trigger), → S3 (write), → Glue Catalog (metadata) |
| **Athena** | SQL queries | ← Glue Catalog (schema), → S3 (read), → QuickSight (data source) |
| **CloudFront** | CDN delivery | ← S3 (origin), → Users (HTTPS) |
| **QuickSight** | Visualization | ← Athena (data source) |

## Cost Summary

### Monthly Estimated Costs (Free Tier)

- **S3**: $0 (within free tier)
- **Lambda**: $0 (within free tier)
- **Glue**: ~$1-2 (job runs)
- **Athena**: $0 (within free tier)
- **CloudFront**: $0 (within free tier)
- **QuickSight**: $0 (Standard edition, 5 users)

**Total**: ~$1-2/month (mostly Glue job runs)

### Cost Optimization Tips

1. **Use Partition Filters**: Reduces Athena data scanned
2. **Enable Job Bookmarks**: Avoids reprocessing data
3. **Use SPICE**: Caches QuickSight data
4. **Optimize Glue Workers**: Use minimum needed
5. **Set S3 Lifecycle Policies**: Archive old data

## Why These Services?

### Serverless Architecture
- No infrastructure management
- Automatic scaling
- Pay only for what you use
- High availability built-in

### Cost-Effective
- All services have free tiers
- Pay-per-use pricing
- No upfront costs
- Suitable for learning/prototyping

### Integrated Ecosystem
- Services work seamlessly together
- Shared IAM and security model
- Unified monitoring (CloudWatch)
- Easy to extend

### Production-Ready
- Enterprise-grade reliability
- Security best practices
- Compliance certifications
- Global infrastructure

