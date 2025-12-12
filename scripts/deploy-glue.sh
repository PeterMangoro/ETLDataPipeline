#!/bin/bash

# Deploy AWS Glue ETL Job
# This script uploads the Glue script to S3 and creates/updates the Glue job

set -e

# Colors
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m'

# Load environment variables
if [ -f .env.created ]; then
    export $(cat .env.created | grep -v '^#' | xargs)
elif [ -f .env ]; then
    export $(cat .env | grep -v '^#' | xargs)
else
    echo -e "${RED}Error: No .env or .env.created file found${NC}"
    exit 1
fi

REGION=${AWS_REGION:-us-east-1}
PROFILE=${AWS_PROFILE:-default}

echo -e "${GREEN}========================================${NC}"
echo -e "${GREEN}Deploying AWS Glue ETL Job${NC}"
echo -e "${GREEN}========================================${NC}"
echo ""

GLUE_JOB_NAME="${GLUE_JOB_NAME:-sales-etl-job}"
GLUE_SCRIPTS_BUCKET="${S3_GLUE_SCRIPTS_BUCKET}"
GLUE_ROLE_ARN="${GLUE_ROLE_ARN}"
GLUE_SCRIPT="glue/scripts/etl_sales_data.py"
S3_SCRIPT_PATH="s3://${GLUE_SCRIPTS_BUCKET}/scripts/etl_sales_data.py"

if [ -z "$GLUE_SCRIPTS_BUCKET" ] || [ -z "$GLUE_ROLE_ARN" ]; then
    echo -e "${RED}Error: GLUE_SCRIPTS_BUCKET and GLUE_ROLE_ARN must be set${NC}"
    exit 1
fi

# Upload Glue script to S3
echo -e "${YELLOW}Step 1: Uploading Glue script to S3...${NC}"
if [ ! -f "$GLUE_SCRIPT" ]; then
    echo -e "${RED}Error: Glue script not found at $GLUE_SCRIPT${NC}"
    exit 1
fi

aws s3 cp "$GLUE_SCRIPT" "$S3_SCRIPT_PATH" \
    --profile "$PROFILE" \
    --region "$REGION"

echo -e "${GREEN}  ✓ Uploaded script to $S3_SCRIPT_PATH${NC}"

# Check if Glue job exists
echo -e "${YELLOW}Step 2: Creating/updating Glue job...${NC}"
if aws glue get-job --job-name "$GLUE_JOB_NAME" --profile "$PROFILE" --region "$REGION" > /dev/null 2>&1; then
    echo "  Updating existing job..."
    aws glue update-job \
        --job-name "$GLUE_JOB_NAME" \
        --job-update "{
            \"Role\": \"${GLUE_ROLE_ARN}\",
            \"Command\": {
                \"Name\": \"glueetl\",
                \"ScriptLocation\": \"${S3_SCRIPT_PATH}\",
                \"PythonVersion\": \"3\"
            },
            \"DefaultArguments\": {
                \"--job-bookmark-option\": \"job-bookmark-enable\",
                \"--enable-metrics\": \"true\",
                \"--enable-continuous-cloudwatch-log\": \"true\"
            },
            \"MaxRetries\": 2,
            \"Timeout\": 60,
            \"GlueVersion\": \"4.0\",
            \"NumberOfWorkers\": 2,
            \"WorkerType\": \"G.1X\"
        }" \
        --profile "$PROFILE" \
        --region "$REGION" > /dev/null
else
    echo "  Creating new job..."
    aws glue create-job \
        --name "$GLUE_JOB_NAME" \
        --role "$GLUE_ROLE_ARN" \
        --command "{
            \"Name\": \"glueetl\",
            \"ScriptLocation\": \"${S3_SCRIPT_PATH}\",
            \"PythonVersion\": \"3\"
        }" \
        --default-arguments "{
            \"--job-bookmark-option\": \"job-bookmark-enable\",
            \"--enable-metrics\": \"true\",
            \"--enable-continuous-cloudwatch-log\": \"true\"
        }" \
        --max-retries 2 \
        --timeout 60 \
        --glue-version "4.0" \
        --number-of-workers 2 \
        --worker-type "G.1X" \
        --description "Sales Pipeline ETL Job - Cleans and transforms sales data" \
        --profile "$PROFILE" \
        --region "$REGION" > /dev/null
fi

echo -e "${GREEN}  ✓ Glue job configured: $GLUE_JOB_NAME${NC}"

echo ""
echo -e "${GREEN}========================================${NC}"
echo -e "${GREEN}Glue Deployment Complete!${NC}"
echo -e "${GREEN}========================================${NC}"
echo ""
echo "Glue Job Details:"
echo "  Name: $GLUE_JOB_NAME"
echo "  Script: $S3_SCRIPT_PATH"
echo "  Role: $GLUE_ROLE_ARN"
echo ""
echo -e "${YELLOW}Next Steps:${NC}"
echo "  1. Configure S3 event trigger for Lambda"
echo "  2. Test the ETL pipeline by generating sample data"

