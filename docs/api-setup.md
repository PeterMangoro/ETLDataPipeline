# API Gateway + Lambda Setup Guide

## Overview

This guide explains how to set up the API Gateway + Lambda endpoint that queries Athena and returns analytics data for the frontend dashboard.

## Architecture

```
Frontend (Nuxt) → API Gateway → Lambda → Athena → S3 (Parquet Data)
```

## Components

### 1. Lambda Function (`lambda/analytics-api/`)

- **Purpose**: Executes Athena queries and transforms results for frontend
- **Runtime**: Python 3.11
- **Timeout**: 60 seconds
- **Memory**: 256 MB

**Functions**:
- `get_revenue_by_month()` - Monthly revenue trends
- `get_top_products()` - Top products by revenue
- `get_revenue_by_region()` - Regional sales performance
- `get_category_performance()` - Category analysis
- `get_summary_stats()` - Overall statistics

### 2. API Gateway

- **Type**: REST API
- **Endpoint**: `/analytics`
- **Method**: GET
- **CORS**: Enabled for all origins

### 3. IAM Permissions

The Lambda execution role needs:
- Athena: `StartQueryExecution`, `GetQueryExecution`, `GetQueryResults`
- Glue: `GetDatabase`, `GetTable`
- S3: Read access to Athena results bucket

## Deployment Steps

### Step 1: Deploy Lambda Function

```bash
bash scripts/deploy-analytics-api.sh
```

This script:
- Creates deployment package
- Creates/updates Lambda function
- Adds Athena permissions to IAM role

### Step 2: Setup API Gateway

```bash
bash scripts/setup-api-gateway.sh
```

This script:
- Creates REST API
- Creates `/analytics` resource
- Sets up GET method with Lambda integration
- Configures CORS
- Deploys API to `prod` stage

### Step 3: Update Frontend Configuration

The API URL is automatically configured in `frontend/nuxt.config.ts`:

```typescript
apiBaseUrl: 'https://YOUR_API_ID.execute-api.us-east-1.amazonaws.com/prod'
```

Or set via environment variable:
```bash
export API_BASE_URL='https://YOUR_API_ID.execute-api.us-east-1.amazonaws.com/prod'
```

### Step 4: Redeploy Frontend

```bash
bash scripts/deploy-frontend.sh
```

## API Response Format

The `/analytics` endpoint returns:

```json
{
  "stats": {
    "totalRevenue": 125430.50,
    "totalOrders": 1245,
    "avgOrderValue": 100.75,
    "activeProducts": 8
  },
  "charts": {
    "revenue": {
      "labels": ["2024-01", "2024-02", ...],
      "values": [15000, 18000, ...]
    },
    "products": {
      "labels": ["Laptop", "Monitor", ...],
      "values": [45000, 35000, ...]
    },
    "regions": {
      "labels": ["North", "South", ...],
      "values": [30000, 28000, ...]
    },
    "categories": {
      "labels": ["Electronics", "Furniture", ...],
      "values": [115000, 8000, ...]
    }
  }
}
```

## Testing

### Test API Endpoint

```bash
curl https://YOUR_API_ID.execute-api.us-east-1.amazonaws.com/prod/analytics
```

### Test from Frontend

1. Open browser DevTools (F12)
2. Go to Network tab
3. Refresh dashboard page
4. Look for `/analytics` request
5. Check response in Console tab for debug logs

## Troubleshooting

### API Returns 500 Error

1. **Check Lambda logs**:
   ```bash
   aws logs tail /aws/lambda/sales-analytics-api-{id} --follow
   ```

2. **Verify Athena table exists**:
   ```bash
   aws athena list-table-metadata --catalog-name AwsDataCatalog --database-name sales_analytics
   ```

3. **Check IAM permissions**:
   - Lambda role has Athena permissions
   - Lambda role has S3 access to results bucket

### No Data Returned

1. **Verify data exists in Athena**:
   ```sql
   SELECT COUNT(*) FROM cleaned_sales WHERE status = 'completed';
   ```

2. **Check query execution**:
   - Look for query execution IDs in Lambda logs
   - Check Athena query history in AWS Console

### CORS Errors

- Verify OPTIONS method is configured in API Gateway
- Check response headers include `Access-Control-Allow-Origin: *`

## Cost Considerations

- **API Gateway**: $3.50 per million requests (first 1M free/month)
- **Lambda**: Free tier includes 1M requests/month
- **Athena**: $5 per TB scanned (first 10 queries free/month)

## Next Steps

After API is working:

1. ✅ Test all endpoints
2. ✅ Verify frontend displays real data
3. ✅ Monitor Lambda logs for errors
4. ✅ Set up CloudWatch alarms (optional)
5. ➡️ Set up QuickSight dashboards

