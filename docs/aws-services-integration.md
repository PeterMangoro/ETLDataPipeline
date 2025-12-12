# AWS Services Integration Guide

## Complete List of AWS Services Used

This project uses **8 core AWS services** to build a complete serverless data pipeline and analytics system:

1. **Amazon S3** (Simple Storage Service)
2. **AWS Lambda**
3. **AWS Glue**
4. **Amazon Athena**
5. **Amazon CloudFront**
6. **Amazon QuickSight**
7. **Amazon API Gateway**
8. **AWS IAM** (Identity and Access Management)

Additionally, **AWS CloudWatch** is used for monitoring and logging (integrated with all services).

---

## 1. Amazon S3 (Simple Storage Service)

### Purpose
Object storage for data files, scripts, and static website hosting.

### Buckets Created

| Bucket Name | Purpose | Contents |
|------------|---------|----------|
| `sales-raw-data-{id}` | Raw data storage | CSV files with sales data |
| `sales-clean-data-{id}` | Processed data storage | Parquet files (partitioned by date) |
| `sales-dashboard-{id}` | Static website hosting | Nuxt 4 frontend files |
| `sales-glue-scripts-{id}` | ETL scripts storage | Glue Python scripts |
| `sales-athena-results-{id}` | Query results storage | Athena query output files |

### Key Features
- **Versioning**: Enabled on all buckets for data recovery
- **Event Notifications**: Triggers Lambda on file uploads
- **Static Website Hosting**: Enabled on dashboard bucket
- **Lifecycle Policies**: Can be configured for cost optimization
- **CORS**: Configured for CloudFront access

### Integration Points
- **→ Lambda**: S3 events trigger Lambda functions
- **→ Glue**: Glue reads from raw bucket, writes to clean bucket
- **→ Athena**: Athena queries Parquet files in clean bucket
- **→ CloudFront**: CloudFront serves static files from dashboard bucket
- **→ API Gateway**: Results bucket stores Athena query outputs

---

## 2. AWS Lambda

### Purpose
Serverless compute for event-driven processing and API endpoints.

### Lambda Functions

#### Function 1: `sales-data-generator`
- **Purpose**: Generate sample sales CSV data
- **Trigger**: Manual invocation or scheduled
- **Runtime**: Python 3.11
- **Memory**: 256 MB
- **Actions**:
  - Generates CSV files with sales data
  - Includes data quality issues for ETL demonstration
  - Uploads files to S3 raw bucket

#### Function 2: `sales-glue-trigger`
- **Purpose**: Start Glue ETL job when CSV is uploaded
- **Trigger**: S3 event notification (on CSV upload)
- **Runtime**: Python 3.11
- **Memory**: 256 MB
- **Actions**:
  - Receives S3 event notification
  - Extracts bucket and key from event
  - Starts Glue ETL job with parameters
  - Handles errors and logging

#### Function 3: `analytics-api`
- **Purpose**: Query Athena and return analytics data for frontend
- **Trigger**: API Gateway HTTP requests
- **Runtime**: Python 3.11
- **Memory**: 512 MB
- **Timeout**: 30 seconds
- **Actions**:
  - Executes parallel Athena queries
  - Aggregates revenue, product, region, and category data
  - Returns JSON response for frontend dashboard
  - Handles CORS headers

### Integration Points
- **← S3**: Receives event notifications from S3
- **→ Glue**: Starts Glue ETL jobs via API
- **→ S3**: Reads/writes S3 objects
- **→ Athena**: Executes SQL queries via boto3
- **← API Gateway**: Receives HTTP requests
- **→ CloudWatch**: Logs execution and errors

---

## 3. AWS Glue

### Purpose
Serverless ETL service for data cleaning and transformation.

### Components

#### Glue ETL Job: `sales-etl-job`
- **Engine**: Apache Spark (Glue 4.0)
- **Workers**: 2 G.1X workers
- **Script**: Python (PySpark)
- **Processing Steps**:
  1. Read CSV from S3 raw bucket
  2. Remove records with missing critical fields
  3. Standardize text fields (trim, case normalization)
  4. Fix missing prices and amounts
  5. Validate and filter invalid dates
  6. Extract date components (year, month, day)
  7. Calculate derived fields (discount_amount, net_amount)
  8. Write cleaned data as Parquet to S3 clean bucket
  9. Partition by year/month/day for efficient querying

#### Glue Data Catalog
- **Database**: `sales_analytics`
- **Table**: `cleaned_sales`
- **Purpose**: Stores metadata (schema, partitions) for Athena
- **Location**: `s3://sales-clean-data-{id}/clean/sales/`

### Integration Points
- **← Lambda**: Receives job start requests from Lambda
- **→ S3**: Reads CSV from raw bucket, writes Parquet to clean bucket
- **→ Glue Catalog**: Updates metadata after processing
- **→ CloudWatch**: Logs job execution and metrics

---

## 4. Amazon Athena

### Purpose
Serverless SQL query service for analytics on S3 data.

### Configuration
- **Database**: `sales_analytics`
- **Table**: `cleaned_sales`
- **Data Source**: S3 Parquet files in clean bucket
- **Partitioning**: By year/month/day
- **Partition Projection**: Enabled (no MSCK REPAIR needed)
- **Workgroup**: `primary`
- **Query Results**: Stored in `s3://sales-athena-results-{id}/query-results/`

### Sample Queries
- Total revenue by month
- Top products by revenue
- Revenue by region
- Category performance
- Order status distribution

### Integration Points
- **← Glue Catalog**: Reads table schema and partition metadata
- **→ S3**: Queries Parquet files directly from clean bucket
- **→ S3**: Writes query results to results bucket
- **← Lambda**: Receives query requests from analytics-api Lambda
- **→ QuickSight**: Serves as data source for QuickSight dashboards

---

## 5. Amazon CloudFront

### Purpose
Global CDN for fast, secure content delivery.

### Configuration
- **Distribution ID**: `E24QVMYB9BBS17`
- **Domain**: `d24qvmyb9bbs17.cloudfront.net`
- **Origin**: S3 dashboard bucket
- **Protocol**: HTTPS only (HTTP redirects to HTTPS)
- **Caching**: 
  - Assets: 1 day cache
  - HTML: No cache (for SPA routing)
- **Error Pages**: 404 → index.html (for SPA routing)
- **Compression**: Enabled
- **Origin Access Identity (OAI)**: Configured for secure S3 access

### Integration Points
- **← S3**: Serves static files from dashboard bucket
- **→ Users**: Delivers content via HTTPS globally
- **→ CloudWatch**: Logs access and performance metrics

---

## 6. Amazon QuickSight

### Purpose
Business intelligence service for interactive dashboards and visualizations.

### Configuration
- **Data Source**: Athena (`sales_analytics.cleaned_sales`)
- **Import Mode**: SPICE (in-memory cache)
- **Refresh Schedule**: Daily at 2 AM UTC
- **Edition**: Standard (free for up to 5 users)

### Features
- Real-time data connection to Athena
- Interactive filters and drill-downs
- Multiple visualization types (KPIs, charts, graphs)
- Sharing and collaboration
- Mobile-friendly dashboards

### Integration Points
- **← Athena**: Queries data from Athena tables
- **← S3**: Can also connect directly to S3 data sources
- **→ Users**: Provides interactive dashboards

---

## 7. Amazon API Gateway

### Purpose
REST API endpoint for frontend to access analytics data.

### Configuration
- **API Name**: `sales-analytics-api`
- **Endpoint**: `/analytics`
- **Methods**: GET, OPTIONS (for CORS)
- **Integration**: Lambda (`analytics-api`)
- **Stage**: `prod`
- **URL**: `https://t31qg9w7w2.execute-api.us-east-1.amazonaws.com/prod/analytics`

### Features
- CORS enabled for frontend access
- Lambda proxy integration
- Request/response transformation
- API key authentication (optional)

### Integration Points
- **← Frontend**: Receives HTTP requests from Nuxt dashboard
- **→ Lambda**: Invokes analytics-api Lambda function
- **→ CloudWatch**: Logs API requests and responses

---

## 8. AWS IAM (Identity and Access Management)

### Purpose
Security and access control for all AWS services.

### Roles Created

#### Lambda Execution Roles
- **Purpose**: Grant Lambda functions permissions to access other services
- **Permissions**:
  - S3 read/write access (raw and clean buckets)
  - Glue start job permission
  - Athena query execution
  - CloudWatch Logs write access

#### Glue Service Role
- **Purpose**: Grant Glue jobs permissions to access resources
- **Permissions**:
  - S3 read/write access (all relevant buckets)
  - Glue catalog read/write access
  - CloudWatch Logs write access

#### CloudFront Origin Access Identity (OAI)
- **Purpose**: Secure S3 bucket access from CloudFront
- **Configuration**: OAI created and associated with CloudFront distribution
- **S3 Policy**: Grants OAI read access to dashboard bucket

### Integration Points
- **→ All Services**: Provides security and access control
- **→ S3**: Bucket policies control access
- **→ Lambda**: Execution roles grant permissions
- **→ Glue**: Service role enables job execution

---

## 9. AWS CloudWatch (Monitoring)

### Purpose
Monitoring, logging, and alerting for all AWS services.

### Usage

#### CloudWatch Logs
- **Lambda Logs**: Execution logs for all Lambda functions
- **Glue Logs**: ETL job execution logs
- **API Gateway Logs**: Request/response logs

#### CloudWatch Metrics
- **Lambda Metrics**: Invocations, errors, duration, throttles
- **Glue Metrics**: Job runs, success/failure, duration
- **API Gateway Metrics**: Request count, latency, errors
- **CloudFront Metrics**: Requests, cache hit rate, data transfer

#### CloudWatch Alarms (Optional)
- Can be configured for:
  - Glue job failures
  - High Lambda error rates
  - API Gateway 5xx errors
  - Cost thresholds

### Integration Points
- **← All Services**: Receives logs and metrics from all AWS services
- **→ SNS**: Can trigger notifications via alarms

---

## Complete Data Flow

### End-to-End Pipeline Flow

```
┌─────────────────────────────────────────────────────────────────┐
│                    DATA PIPELINE FLOW                          │
└─────────────────────────────────────────────────────────────────┘

1. DATA GENERATION
   ┌─────────────────────┐
   │ Lambda              │
   │ (data-generator)    │
   └──────────┬──────────┘
              │ Generates CSV
              ▼
   ┌─────────────────────┐
   │ S3 Raw Bucket       │
   │ (CSV files)         │
   └──────────┬──────────┘

2. EVENT TRIGGER
              │ S3 Event Notification
              ▼
   ┌─────────────────────┐
   │ Lambda              │
   │ (glue-trigger)      │
   └──────────┬──────────┘
              │ Starts Glue Job
              ▼
   ┌─────────────────────┐
   │ AWS Glue ETL Job    │
   └──────────┬──────────┘

3. ETL PROCESSING
              │ Reads CSV
              │ Cleans & Transforms
              │ Writes Parquet
              ▼
   ┌─────────────────────┐
   │ S3 Clean Bucket     │
   │ (Parquet files)     │
   └──────────┬──────────┘
              │
              │ Updates Metadata
              ▼
   ┌─────────────────────┐
   │ Glue Data Catalog   │
   │ (Schema & Partitions)│
   └──────────┬──────────┘

4. ANALYTICS LAYER
              │ Reads Metadata
              │ Queries Parquet Files
              ▼
   ┌─────────────────────┐
   │ Amazon Athena       │
   │ (SQL Queries)       │
   └──────────┬──────────┘
              │
        ┌─────┴─────┐
        │           │
        ▼           ▼
   ┌─────────┐  ┌──────────────────┐
   │QuickSight│  │ API Gateway      │
   │(Dashboards)│ │ (REST API)      │
   └─────────┘  └──────────┬───────┘
                            │
                            │ Invokes Lambda
                            ▼
                    ┌──────────────────┐
                    │ Lambda           │
                    │ (analytics-api)  │
                    └──────────┬───────┘
                               │ Queries Athena
                               │ Returns JSON
                               ▼
                    ┌──────────────────┐
                    │ Frontend         │
                    │ (Nuxt Dashboard) │
                    └──────────┬───────┘

5. FRONTEND DELIVERY
                               │ Built & Deployed
                               ▼
                    ┌──────────────────┐
                    │ S3 Dashboard     │
                    │ Bucket           │
                    └──────────┬───────┘
                               │ Serves Files
                               ▼
                    ┌──────────────────┐
                    │ CloudFront CDN   │
                    │ (HTTPS)          │
                    └──────────┬───────┘
                               │
                               ▼
                          [End Users]
```

---

## Service Integration Matrix

| Service | Integrates With | Integration Method | Purpose |
|---------|----------------|-------------------|---------|
| **S3** | Lambda | Event Notifications | Triggers Lambda on file upload |
| **S3** | Glue | Direct Read/Write | Glue reads CSV, writes Parquet |
| **S3** | Athena | Direct Query | Athena queries Parquet files |
| **S3** | CloudFront | Origin | CloudFront serves static files |
| **Lambda** | Glue | boto3 API | Lambda starts Glue jobs |
| **Lambda** | S3 | boto3 API | Lambda reads/writes S3 objects |
| **Lambda** | Athena | boto3 API | Lambda executes SQL queries |
| **Lambda** | API Gateway | HTTP Integration | API Gateway invokes Lambda |
| **Lambda** | CloudWatch | Automatic | Lambda logs to CloudWatch |
| **Glue** | Glue Catalog | Automatic | Glue updates catalog metadata |
| **Glue** | CloudWatch | Automatic | Glue logs to CloudWatch |
| **Athena** | Glue Catalog | Metadata Query | Athena reads schema from catalog |
| **Athena** | S3 | Direct Query | Athena queries Parquet files |
| **Athena** | QuickSight | Data Source | QuickSight queries Athena |
| **Athena** | Lambda | boto3 API | Lambda queries Athena |
| **API Gateway** | Lambda | Lambda Integration | API Gateway invokes Lambda |
| **API Gateway** | CloudWatch | Automatic | API Gateway logs to CloudWatch |
| **CloudFront** | S3 | Origin Access | CloudFront serves S3 files |
| **CloudFront** | CloudWatch | Automatic | CloudFront logs to CloudWatch |
| **QuickSight** | Athena | Data Source | QuickSight queries Athena |
| **IAM** | All Services | Policies & Roles | IAM provides security |

---

## Service Responsibilities Summary

| Service | Primary Responsibility | Key Feature | Cost Model |
|---------|----------------------|-------------|------------|
| **S3** | Data storage | 99.999999999% durability | Pay per GB stored |
| **Lambda** | Event processing | Serverless, auto-scaling | Pay per request + compute time |
| **Glue** | ETL transformation | Spark-based processing | Pay per DPU-hour |
| **Athena** | SQL analytics | Pay-per-query | Pay per TB scanned |
| **CloudFront** | Content delivery | Global CDN | Pay per GB transferred |
| **QuickSight** | Visualization | Interactive dashboards | Free tier available |
| **API Gateway** | REST API | HTTP endpoint | Pay per API call |
| **IAM** | Security | Access control | Free |
| **CloudWatch** | Monitoring | Logs and metrics | Free tier available |

---

## Cost Summary

### Free Tier Coverage

| Service | Free Tier | This Project Usage |
|---------|-----------|-------------------|
| **S3** | 5GB storage, 20K GET requests/month | ✅ Within free tier |
| **Lambda** | 1M requests/month, 400K GB-seconds | ✅ Within free tier |
| **Glue** | First 10K objects cataloged | ✅ Within free tier |
| **Athena** | 10GB data scanned/month | ✅ Within free tier |
| **CloudFront** | 1TB data transfer/month | ✅ Within free tier |
| **API Gateway** | 1M API calls/month | ✅ Within free tier |
| **QuickSight** | Standard edition (5 users) | ✅ Free |
| **CloudWatch** | 10 custom metrics, 5GB logs | ✅ Mostly free |

### Estimated Monthly Cost

- **S3**: $0 (within free tier)
- **Lambda**: $0 (within free tier)
- **Glue**: ~$1-2 (job runs, ~$0.03 per run)
- **Athena**: $0 (within free tier)
- **CloudFront**: $0 (within free tier)
- **API Gateway**: $0 (within free tier)
- **QuickSight**: $0 (Standard edition)
- **CloudWatch**: $0 (within free tier)

**Total Estimated Cost**: ~$1-2/month (mostly Glue job runs)

---

## Architecture Benefits

### Serverless Design
- **No Infrastructure Management**: All services are fully managed
- **Automatic Scaling**: Services scale based on demand
- **High Availability**: Built-in redundancy and failover
- **Pay-Per-Use**: Only pay for what you use

### Cost-Effective
- **Free Tier**: All services offer free tier options
- **No Upfront Costs**: No servers or infrastructure to purchase
- **Optimized Storage**: Parquet format reduces storage costs
- **Efficient Queries**: Partitioning reduces Athena scan costs

### Integrated Ecosystem
- **Seamless Integration**: Services work together natively
- **Shared Security**: IAM provides unified access control
- **Unified Monitoring**: CloudWatch monitors all services
- **Easy to Extend**: Can add more services as needed

### Production-Ready
- **Enterprise-Grade**: AWS services are production-tested
- **Security**: IAM, encryption, and access controls
- **Compliance**: Meets various compliance requirements
- **Global Infrastructure**: CloudFront provides global reach

---

## Security Architecture

### Access Control
- **IAM Roles**: Least privilege principle for all services
- **S3 Bucket Policies**: Control access to data buckets
- **CloudFront OAI**: Secure S3 access from CloudFront
- **API Gateway**: Can add API keys and authentication

### Data Protection
- **Encryption**: S3 encryption at rest and in transit
- **HTTPS**: CloudFront enforces HTTPS
- **Private Buckets**: Data buckets are private by default
- **VPC**: Can be extended with VPC for additional security

### Monitoring
- **CloudWatch Logs**: Track all service activities
- **CloudWatch Metrics**: Monitor performance and errors
- **CloudTrail**: Can be enabled for audit logging

---

## Scalability Considerations

### Current Architecture Scales To:
- **Data Volume**: Petabytes of data (S3)
- **Requests**: Millions of API calls (API Gateway)
- **Concurrent Users**: Thousands (CloudFront)
- **ETL Jobs**: Hundreds of parallel jobs (Glue)
- **Queries**: Thousands of concurrent queries (Athena)

### Scaling Strategies
- **Horizontal Scaling**: All services scale automatically
- **Partitioning**: Date-based partitioning enables parallel processing
- **Caching**: CloudFront and SPICE reduce load
- **Async Processing**: Lambda and Glue handle async workloads

---

## Monitoring and Observability

### CloudWatch Integration
- **Logs**: All services log to CloudWatch
- **Metrics**: Key metrics tracked automatically
- **Alarms**: Can be configured for alerts
- **Dashboards**: Can create custom dashboards

### Key Metrics to Monitor
- **Lambda**: Invocations, errors, duration
- **Glue**: Job success rate, duration, DPU usage
- **Athena**: Query count, data scanned, execution time
- **API Gateway**: Request count, latency, errors
- **CloudFront**: Requests, cache hit rate, data transfer
- **S3**: Bucket size, request count, errors

---

## Disaster Recovery

### Data Durability
- **S3**: 99.999999999% durability (11 nines)
- **Versioning**: Enabled on all buckets
- **Cross-Region Replication**: Can be configured
- **Backup**: S3 provides automatic backup

### Recovery Strategies
- **Point-in-Time Recovery**: S3 versioning enables recovery
- **Multi-Region**: Can replicate to multiple regions
- **Automated Backups**: Can configure lifecycle policies
- **Infrastructure as Code**: Scripts enable quick recovery

---

## Future Enhancements

### Potential Additions
1. **Amazon Kinesis**: Real-time streaming data processing
2. **Amazon SNS**: Notifications for job completion
3. **Amazon SQS**: Queue-based processing
4. **AWS Step Functions**: Orchestrate complex workflows
5. **Amazon SageMaker**: Machine learning predictions
6. **Amazon Redshift**: Data warehouse for complex analytics
7. **AWS Glue DataBrew**: Visual data preparation
8. **Amazon EventBridge**: Event-driven architecture

---

## Conclusion

This project demonstrates a complete serverless data pipeline using 8 core AWS services that work together seamlessly:

1. **S3** stores data at every stage
2. **Lambda** handles event-driven processing
3. **Glue** performs ETL transformations
4. **Athena** enables SQL analytics
5. **CloudFront** delivers content globally
6. **QuickSight** provides business intelligence
7. **API Gateway** exposes REST APIs
8. **IAM** ensures security throughout

The architecture is:
- ✅ **Serverless**: No infrastructure to manage
- ✅ **Cost-Effective**: Leverages free tiers
- ✅ **Scalable**: Handles growth automatically
- ✅ **Secure**: IAM and encryption throughout
- ✅ **Production-Ready**: Enterprise-grade services

This design pattern can be extended and adapted for various data analytics use cases.

