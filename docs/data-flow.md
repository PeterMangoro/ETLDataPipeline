# Data Flow Documentation

## Complete Data Pipeline Flow

### Phase 1: Data Ingestion

```
┌──────────────┐
│   Developer  │
│   or System  │
└──────┬───────┘
       │
       │ Invoke Lambda
       ▼
┌──────────────────┐
│ Lambda: Data     │
│ Generator        │
│                  │
│ • Generate CSV   │
│ • Add timestamps │
│ • Include issues │
└──────┬───────────┘
       │
       │ Upload CSV
       ▼
┌──────────────────┐
│  S3 Raw Bucket   │
│  raw/sales/      │
│                  │
│ sales_data_*.csv │
└──────┬───────────┘
```

### Phase 2: Event Trigger

```
┌──────────────────┐
│  S3 Raw Bucket    │
│  (New CSV File)  │
└──────┬───────────┘
       │
       │ S3 Event Notification
       │ (ObjectCreated:*)
       ▼
┌──────────────────┐
│ Lambda: Glue     │
│ Trigger          │
│                  │
│ • Extract S3 info│
│ • Start Glue job │
│ • Pass parameters│
└──────┬───────────┘
       │
       │ Start Job Run
       ▼
┌──────────────────┐
│  AWS Glue Job    │
│  (ETL Process)   │
└──────┬───────────┘
```

### Phase 3: ETL Processing

```
┌──────────────────┐
│  AWS Glue ETL    │
│                  │
│ Step 1: Read CSV │
│   from S3 raw    │
└──────┬───────────┘
       │
       ▼
┌──────────────────┐
│ Step 2: Clean    │
│ • Remove nulls    │
│ • Fix dates       │
│ • Standardize     │
└──────┬───────────┘
       │
       ▼
┌──────────────────┐
│ Step 3: Transform│
│ • Extract dates   │
│ • Calculate fields│
│ • Validate data  │
└──────┬───────────┘
       │
       ▼
┌──────────────────┐
│ Step 4: Write    │
│ Parquet to S3    │
│ clean (partitioned)│
└──────┬───────────┘
       │
       ▼
┌──────────────────┐
│ S3 Clean Bucket  │
│ clean/sales/     │
│                  │
│ year/month/day/  │
│ *.parquet        │
└──────┬───────────┘
```

### Phase 4: Analytics

```
┌──────────────────┐
│ S3 Clean Bucket  │
│ (Parquet Files)  │
└──────┬───────────┘
       │
       ├──────────────────┐
       │                  │
       ▼                  ▼
┌──────────────┐  ┌──────────────┐
│   Athena     │  │  QuickSight │
│              │  │              │
│ SQL Queries  │  │ Dashboards   │
│              │  │              │
│ • Revenue    │  │ • Visuals    │
│ • Products   │  │ • Filters    │
│ • Regions    │  │ • Sharing    │
└──────────────┘  └──────────────┘
```

### Phase 5: Frontend Access

```
┌──────────────────┐
│   CloudFront     │
│   (HTTPS CDN)    │
│                  │
│ d1du5nvx9lhzdt   │
│ .cloudfront.net  │
└──────┬───────────┘
       │
       │ Serves static files
       ▼
┌──────────────────┐
│  S3 Dashboard    │
│  (Nuxt 4 SPA)    │
│                  │
│ • index.html     │
│ • JavaScript     │
│ • CSS            │
└──────┬───────────┘
       │
       │ (Future: API calls)
       ▼
┌──────────────────┐
│  API Gateway     │
│  (REST API)      │
│                  │
│ • /analytics     │
│ • Query Athena   │
└──────────────────┘
```

## Detailed Data Transformation

### Input Data (Raw CSV)

```csv
order_id,customer_id,customer_name,product_id,product_name,category,quantity,unit_price,total_amount,order_date,region,status,discount
ORD12345,CUST1001,Customer_1234,P001,Laptop,Electronics,2,999.99,1999.98,2025-12-01,North,completed,0.1
ORD12346,CUST1002,,P002,Mouse,Electronics,1,29.99,29.99,invalid-date,South,pending,0
```

**Data Quality Issues**:
- Missing customer names
- Missing unit prices
- Invalid dates
- Inconsistent formatting

### Output Data (Cleaned Parquet)

```parquet
order_id: string
customer_id: string
customer_name: string (defaulted to "Unknown" if missing)
product_id: string
product_name: string
category: string
quantity: int
unit_price: double (calculated if missing)
total_amount: double
discount: double
discount_amount: double (calculated)
net_amount: double (calculated)
order_date: date (validated)
region: string (uppercase)
status: string (lowercase)
year: int (partition)
month: int (partition)
day: int (partition)
```

**Improvements**:
- All critical fields populated
- Dates validated and parsed
- Prices calculated if missing
- Text fields standardized
- Derived fields added
- Partitioned by date

## Data Volume Estimates

### Sample Data
- **Raw CSV**: ~20KB per 200 records
- **Cleaned Parquet**: ~4-5KB per 200 records (75% compression)
- **Daily Volume**: ~1MB CSV → ~200KB Parquet

### Scaling
- **Monthly**: ~30MB CSV → ~6MB Parquet
- **Yearly**: ~360MB CSV → ~72MB Parquet
- **Athena Queries**: Scan only partitions needed

## Performance Metrics

### ETL Processing
- **Glue Job Duration**: ~2-5 minutes for 200 records
- **Data Reduction**: ~75% (CSV → Parquet)
- **Processing Speed**: ~100 records/second

### Query Performance
- **Athena Query Time**: < 5 seconds for simple queries
- **Data Scanned**: Minimized with partition filters
- **Cost**: ~$0.005 per GB scanned (after free tier)

### Frontend
- **Page Load**: < 2 seconds (CloudFront cached)
- **API Response**: < 1 second (if API configured)
- **Auto-refresh**: Every 5 minutes

## Error Handling

### ETL Errors
- **Invalid Data**: Filtered out, logged
- **Job Failures**: Retry mechanism (2 retries)
- **S3 Errors**: Logged to CloudWatch

### Query Errors
- **Schema Mismatch**: Table schema updated
- **Partition Issues**: Partition projection handles automatically
- **Timeout**: Query cancelled, error returned

### Frontend Errors
- **API Failures**: Fallback to mock data
- **Network Errors**: Error message displayed
- **Loading States**: Spinner shown during fetch

