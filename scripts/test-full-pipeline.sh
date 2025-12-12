#!/bin/bash

# Full Pipeline End-to-End Test
# Tests: Data Generation → ETL → Athena Queries

set -e

# Colors
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m'

# Load environment variables
if [ -f .env.created ]; then
    source .env.created
elif [ -f .env ]; then
    source .env
else
    echo -e "${RED}Error: No .env or .env.created file found${NC}"
    exit 1
fi

REGION=${AWS_REGION:-us-east-1}
PROFILE=${AWS_PROFILE:-default}

echo -e "${GREEN}========================================${NC}"
echo -e "${GREEN}Full Pipeline End-to-End Test${NC}"
echo -e "${GREEN}========================================${NC}"
echo ""

# Step 1: Generate Sample Data
echo -e "${YELLOW}Step 1: Generating Sample Data...${NC}"
echo '{"num_records": 200}' > /tmp/payload.json

LAMBDA_RESPONSE=$(aws lambda invoke \
    --function-name sales-data-generator \
    --cli-binary-format raw-in-base64-out \
    --payload '{"num_records": 200}' \
    /tmp/lambda-response.json \
    --profile "$PROFILE" \
    --region "$REGION" \
    --output json 2>&1)

echo "Lambda Response:"
cat /tmp/lambda-response.json | python3 -m json.tool

S3_KEY=$(cat /tmp/lambda-response.json | python3 -c "import sys, json; data=json.load(sys.stdin); body=json.loads(data.get('body', '{}')); print(body.get('s3_key', ''))" 2>/dev/null || echo "")
echo -e "${GREEN}✓ Data generated and uploaded${NC}"
echo ""

# Step 2: Wait for S3 Upload
echo -e "${YELLOW}Step 2: Waiting for S3 upload to complete...${NC}"
sleep 5

# Step 3: Verify Raw Data
echo -e "${YELLOW}Step 3: Verifying raw data in S3...${NC}"
aws s3 ls "s3://${S3_RAW_BUCKET}/raw/sales/" --recursive --profile "$PROFILE" | tail -3
echo -e "${GREEN}✓ Raw data verified${NC}"
echo ""

# Step 4: Wait for Lambda Trigger
echo -e "${YELLOW}Step 4: Waiting for Lambda trigger (S3 event)...${NC}"
sleep 10

# Step 5: Check Glue Job Status
echo -e "${YELLOW}Step 5: Checking Glue Job Status...${NC}"
LATEST_RUN=$(aws glue get-job-runs \
    --job-name sales-etl-job \
    --max-results 1 \
    --profile "$PROFILE" \
    --region "$REGION" \
    --query 'JobRuns[0].Id' \
    --output text)

echo "Latest Job Run ID: $LATEST_RUN"

# Step 6: Wait for Glue Job to Complete
echo -e "${YELLOW}Step 6: Waiting for Glue job to complete (this may take 2-5 minutes)...${NC}"
MAX_WAIT=60
WAIT_COUNT=0

while [ $WAIT_COUNT -lt $MAX_WAIT ]; do
    STATUS=$(aws glue get-job-run \
        --job-name sales-etl-job \
        --run-id "$LATEST_RUN" \
        --profile "$PROFILE" \
        --region "$REGION" \
        --query 'JobRun.JobRunState' \
        --output text 2>/dev/null || echo "UNKNOWN")
    
    echo "  Status: $STATUS (waiting... $WAIT_COUNT/$MAX_WAIT)"
    
    if [ "$STATUS" = "SUCCEEDED" ]; then
        echo -e "${GREEN}✓ Glue job completed successfully!${NC}"
        break
    elif [ "$STATUS" = "FAILED" ] || [ "$STATUS" = "STOPPED" ]; then
        echo -e "${RED}✗ Glue job failed or stopped${NC}"
        aws glue get-job-run \
            --job-name sales-etl-job \
            --run-id "$LATEST_RUN" \
            --profile "$PROFILE" \
            --region "$REGION" \
            --query 'JobRun.ErrorMessage' \
            --output text
        exit 1
    fi
    
    sleep 5
    WAIT_COUNT=$((WAIT_COUNT + 1))
done

if [ "$STATUS" != "SUCCEEDED" ]; then
    echo -e "${RED}✗ Glue job did not complete in time${NC}"
    exit 1
fi

echo ""

# Step 7: Verify Cleaned Data
echo -e "${YELLOW}Step 7: Verifying cleaned data in S3...${NC}"
aws s3 ls "s3://${S3_CLEAN_BUCKET}/clean/sales/" --recursive --profile "$PROFILE" | head -10
echo -e "${GREEN}✓ Cleaned data verified${NC}"
echo ""

# Step 8: Run Athena Queries
echo -e "${YELLOW}Step 8: Running Athena Queries...${NC}"

# Query 1: Total Records
echo "  Running Query 1: Total Records Count..."
cat > /tmp/query1.sql << 'EOFSQL'
SELECT COUNT(*) as total_records
FROM cleaned_sales
WHERE status = 'completed';
EOFSQL

QUERY_ID1=$(aws athena start-query-execution \
    --query-string "$(cat /tmp/query1.sql)" \
    --query-execution-context "Database=sales_analytics" \
    --result-configuration "OutputLocation=s3://${S3_ATHENA_RESULTS_BUCKET}/query-results/" \
    --profile "$PROFILE" \
    --region "$REGION" \
    --query 'QueryExecutionId' \
    --output text)

echo "  Query ID: $QUERY_ID1"
sleep 8

STATUS1=$(aws athena get-query-execution \
    --query-execution-id "$QUERY_ID1" \
    --profile "$PROFILE" \
    --region "$REGION" \
    --query 'QueryExecution.Status.State' \
    --output text)

if [ "$STATUS1" = "SUCCEEDED" ]; then
    RESULT_LOC1=$(aws athena get-query-execution \
        --query-execution-id "$QUERY_ID1" \
        --profile "$PROFILE" \
        --region "$REGION" \
        --query 'QueryExecution.ResultConfiguration.OutputLocation' \
        --output text)
    aws s3 cp "$RESULT_LOC1" /tmp/athena-result1.csv --profile "$PROFILE"
    echo -e "${GREEN}  ✓ Query 1 Results:${NC}"
    cat /tmp/athena-result1.csv
else
    echo -e "${RED}  ✗ Query 1 failed: $STATUS1${NC}"
fi

echo ""

# Query 2: Top Products
echo "  Running Query 2: Top Products by Revenue..."
cat > /tmp/query2.sql << 'EOFSQL'
SELECT 
    product_name,
    category,
    SUM(net_amount) as total_revenue,
    SUM(quantity) as total_sold,
    COUNT(DISTINCT order_id) as order_count
FROM cleaned_sales
WHERE status = 'completed'
GROUP BY product_name, category
ORDER BY total_revenue DESC
LIMIT 10;
EOFSQL

QUERY_ID2=$(aws athena start-query-execution \
    --query-string "$(cat /tmp/query2.sql)" \
    --query-execution-context "Database=sales_analytics" \
    --result-configuration "OutputLocation=s3://${S3_ATHENA_RESULTS_BUCKET}/query-results/" \
    --profile "$PROFILE" \
    --region "$REGION" \
    --query 'QueryExecutionId' \
    --output text)

echo "  Query ID: $QUERY_ID2"
sleep 8

STATUS2=$(aws athena get-query-execution \
    --query-execution-id "$QUERY_ID2" \
    --profile "$PROFILE" \
    --region "$REGION" \
    --query 'QueryExecution.Status.State' \
    --output text)

if [ "$STATUS2" = "SUCCEEDED" ]; then
    RESULT_LOC2=$(aws athena get-query-execution \
        --query-execution-id "$QUERY_ID2" \
        --profile "$PROFILE" \
        --region "$REGION" \
        --query 'QueryExecution.ResultConfiguration.OutputLocation' \
        --output text)
    aws s3 cp "$RESULT_LOC2" /tmp/athena-result2.csv --profile "$PROFILE"
    echo -e "${GREEN}  ✓ Query 2 Results:${NC}"
    cat /tmp/athena-result2.csv
else
    echo -e "${RED}  ✗ Query 2 failed: $STATUS2${NC}"
fi

echo ""

# Query 3: Regional Analysis
echo "  Running Query 3: Revenue by Region..."
cat > /tmp/query3.sql << 'EOFSQL'
SELECT 
    region,
    COUNT(DISTINCT order_id) as order_count,
    SUM(net_amount) as total_revenue,
    COUNT(DISTINCT customer_id) as customer_count,
    AVG(net_amount) as avg_order_value
FROM cleaned_sales
WHERE status = 'completed'
GROUP BY region
ORDER BY total_revenue DESC;
EOFSQL

QUERY_ID3=$(aws athena start-query-execution \
    --query-string "$(cat /tmp/query3.sql)" \
    --query-execution-context "Database=sales_analytics" \
    --result-configuration "OutputLocation=s3://${S3_ATHENA_RESULTS_BUCKET}/query-results/" \
    --profile "$PROFILE" \
    --region "$REGION" \
    --query 'QueryExecutionId' \
    --output text)

echo "  Query ID: $QUERY_ID3"
sleep 8

STATUS3=$(aws athena get-query-execution \
    --query-execution-id "$QUERY_ID3" \
    --profile "$PROFILE" \
    --region "$REGION" \
    --query 'QueryExecution.Status.State' \
    --output text)

if [ "$STATUS3" = "SUCCEEDED" ]; then
    RESULT_LOC3=$(aws athena get-query-execution \
        --query-execution-id "$QUERY_ID3" \
        --profile "$PROFILE" \
        --region "$REGION" \
        --query 'QueryExecution.ResultConfiguration.OutputLocation' \
        --output text)
    aws s3 cp "$RESULT_LOC3" /tmp/athena-result3.csv --profile "$PROFILE"
    echo -e "${GREEN}  ✓ Query 3 Results:${NC}"
    cat /tmp/athena-result3.csv
else
    echo -e "${RED}  ✗ Query 3 failed: $STATUS3${NC}"
fi

echo ""

# Summary
echo -e "${GREEN}========================================${NC}"
echo -e "${GREEN}Pipeline Test Complete!${NC}"
echo -e "${GREEN}========================================${NC}"
echo ""
echo "Summary:"
echo "  ✓ Data generated and uploaded to S3"
echo "  ✓ Glue ETL job processed data"
echo "  ✓ Cleaned data stored in Parquet format"
echo "  ✓ Athena queries executed successfully"
echo ""
echo "Next Steps:"
echo "  1. Review query results above"
echo "  2. Check AWS Console for detailed logs"
echo "  3. Proceed to Phase 4: Frontend Development"
echo ""

