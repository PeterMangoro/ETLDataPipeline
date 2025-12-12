# Phase 2: Data Pipeline Backend (ETL) - Deployment Guide

## Overview

Phase 2 implements the ETL pipeline using:
- **Lambda Data Generator**: Creates sample sales CSV data
- **Lambda Glue Trigger**: Automatically starts Glue job when CSV is uploaded
- **AWS Glue ETL Script**: Cleans and transforms data, writes to Parquet format

## Prerequisites

- Phase 1 completed (S3 buckets and IAM roles created)
- AWS CLI configured
- Python 3.11+ installed (for local testing)
- pip installed

## Deployment Steps

### Step 1: Deploy Lambda Functions

```bash
./scripts/deploy-lambda.sh
```

This script will:
- Package Lambda functions with dependencies
- Create/update Lambda functions in AWS
- Set environment variables
- Configure function settings (timeout, memory)

**Expected Output:**
- `sales-data-generator` Lambda function deployed
- `sales-glue-trigger` Lambda function deployed

### Step 2: Deploy Glue ETL Job

```bash
./scripts/deploy-glue.sh
```

This script will:
- Upload Glue ETL script to S3
- Create/update Glue job configuration
- Set job parameters (workers, timeout, etc.)

**Expected Output:**
- Glue script uploaded to `s3://sales-glue-scripts-{id}/scripts/etl_sales_data.py`
- Glue job `sales-etl-job` created/updated

### Step 3: Configure S3 Event Trigger

```bash
./scripts/setup-s3-trigger.sh
```

This script will:
- Add S3 invoke permission to Lambda
- Configure S3 bucket notification
- Set up trigger for CSV uploads to `raw/sales/`

**Expected Output:**
- S3 event notification configured
- Lambda will trigger automatically on CSV upload

## Testing the Pipeline

### Test 1: Generate Sample Data

Invoke the data generator Lambda:

```bash
aws lambda invoke \
    --function-name sales-data-generator \
    --payload '{"num_records": 100}' \
    response.json

cat response.json
```

**Expected Result:**
- CSV file uploaded to `s3://sales-raw-data-{id}/raw/sales/sales_data_{timestamp}.csv`
- Response shows S3 location and file size

### Test 2: Verify Glue Job Triggered

Check CloudWatch Logs for the trigger Lambda:

```bash
aws logs tail /aws/lambda/sales-glue-trigger --follow
```

**Expected Result:**
- Lambda triggered by S3 event
- Glue job started successfully
- JobRunId returned

### Test 3: Monitor Glue Job Execution

Check Glue job status:

```bash
aws glue get-job-runs \
    --job-name sales-etl-job \
    --max-results 1
```

**Expected Result:**
- Job run status: `RUNNING` or `SUCCEEDED`
- Check job metrics and logs

### Test 4: Verify Cleaned Data

Check S3 for cleaned Parquet files:

```bash
aws s3 ls s3://sales-clean-data-{id}/clean/sales/ --recursive
```

**Expected Result:**
- Parquet files in partitioned structure:
  - `year=2025/month=12/day=11/`
- Files compressed with Snappy

## Manual Testing

### Generate Data Manually

```bash
# Invoke Lambda with more records
aws lambda invoke \
    --function-name sales-data-generator \
    --payload '{"num_records": 500}' \
    response.json
```

### Check S3 Raw Data

```bash
aws s3 ls s3://sales-raw-data-{id}/raw/sales/
aws s3 cp s3://sales-raw-data-{id}/raw/sales/sales_data_*.csv - | head -20
```

### Check S3 Clean Data

```bash
aws s3 ls s3://sales-clean-data-{id}/clean/sales/ --recursive
```

### View Glue Job Logs

```bash
# Get latest job run ID
JOB_RUN_ID=$(aws glue get-job-runs \
    --job-name sales-etl-job \
    --max-results 1 \
    --query 'JobRuns[0].Id' \
    --output text)

# View logs
aws logs tail /aws-glue/jobs/output --follow --filter-pattern "$JOB_RUN_ID"
```

## Troubleshooting

### Lambda Deployment Issues

**Problem**: `zip: command not found`
- **Solution**: Install zip utility: `sudo apt-get install zip` (Linux) or use `brew install zip` (Mac)

**Problem**: `pip: command not found`
- **Solution**: Install pip: `python3 -m ensurepip --upgrade`

**Problem**: Permission denied errors
- **Solution**: Check AWS credentials: `aws sts get-caller-identity`

### Glue Job Issues

**Problem**: Job fails with "Script not found"
- **Solution**: Verify script uploaded: `aws s3 ls s3://sales-glue-scripts-{id}/scripts/`

**Problem**: Job fails with "Access Denied"
- **Solution**: Check Glue role has S3 permissions

**Problem**: Job times out
- **Solution**: Increase timeout in `deploy-glue.sh` or reduce data size

### S3 Trigger Issues

**Problem**: Lambda not triggered on upload
- **Solution**: 
  1. Verify notification config: `aws s3api get-bucket-notification-configuration --bucket {bucket-name}`
  2. Check Lambda permissions: `aws lambda get-policy --function-name sales-glue-trigger`

**Problem**: Lambda triggered but Glue job not started
- **Solution**: Check Lambda logs for errors, verify Glue job name matches

## Data Flow Verification

Complete pipeline flow:

1. ✅ CSV uploaded to S3 raw bucket
2. ✅ S3 event triggers Lambda
3. ✅ Lambda starts Glue job
4. ✅ Glue reads CSV, cleans data
5. ✅ Glue writes Parquet to clean bucket
6. ✅ Data partitioned by date

## Cost Monitoring

Monitor AWS costs:

- **Lambda**: Check invocations and duration in CloudWatch
- **Glue**: Monitor DPU-hours used (2 workers × G.1X = ~$0.88/hour)
- **S3**: Check storage and request costs

**Cost Optimization Tips:**
- Use Glue job bookmarks to avoid reprocessing
- Set appropriate Glue worker count
- Use S3 lifecycle policies for old data

## Next Steps

After Phase 2 is tested and working:

1. ✅ Verify ETL pipeline processes data correctly
2. ✅ Check data quality in cleaned Parquet files
3. ➡️ Proceed to **Phase 3: Analytics & Query Layer (Athena)**

## Files Created

- `lambda/data-generator/lambda_function.py` - Data generator Lambda
- `lambda/trigger-glue-job/lambda_function.py` - Glue trigger Lambda
- `glue/scripts/etl_sales_data.py` - Glue ETL script
- `scripts/deploy-lambda.sh` - Lambda deployment script
- `scripts/deploy-glue.sh` - Glue deployment script
- `scripts/setup-s3-trigger.sh` - S3 trigger configuration script

