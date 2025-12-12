#!/bin/bash

# Deploy Lambda Functions for Sales Pipeline
# This script packages and deploys both Lambda functions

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
echo -e "${GREEN}Deploying Lambda Functions${NC}"
echo -e "${GREEN}========================================${NC}"
echo ""

# Function to deploy a Lambda function
deploy_lambda() {
    local function_name=$1
    local function_dir=$2
    local handler=$3
    local role_arn=$4
    
    echo -e "${YELLOW}Deploying: $function_name${NC}"
    
    # Create deployment package
    cd "$function_dir"
    
    # Install dependencies if requirements.txt exists
    if [ -f requirements.txt ]; then
        echo "  Installing dependencies..."
        pip install -r requirements.txt -t . --quiet
    fi
    
    # Create zip file
    zip_file="../${function_name}.zip"
    zip -r "$zip_file" . -x "*.git*" "*.zip" "*.pyc" "__pycache__/*" > /dev/null
    
    # Check if function exists
    if aws lambda get-function --function-name "$function_name" --profile "$PROFILE" --region "$REGION" > /dev/null 2>&1; then
        echo "  Updating existing function..."
        aws lambda update-function-code \
            --function-name "$function_name" \
            --zip-file "fileb://$zip_file" \
            --profile "$PROFILE" \
            --region "$REGION" > /dev/null
        
        # Update configuration
        aws lambda update-function-configuration \
            --function-name "$function_name" \
            --handler "$handler" \
            --role "$role_arn" \
            --timeout 60 \
            --memory-size 256 \
            --profile "$PROFILE" \
            --region "$REGION" > /dev/null
    else
        echo "  Creating new function..."
        aws lambda create-function \
            --function-name "$function_name" \
            --runtime python3.11 \
            --role "$role_arn" \
            --handler "$handler" \
            --zip-file "fileb://$zip_file" \
            --timeout 60 \
            --memory-size 256 \
            --description "Sales Pipeline - $function_name" \
            --profile "$PROFILE" \
            --region "$REGION" > /dev/null
    fi
    
    # Clean up
    rm -f "$zip_file"
    rm -rf *.dist-info __pycache__ 2>/dev/null || true
    
    cd - > /dev/null
    echo -e "${GREEN}  ✓ Deployed: $function_name${NC}"
}

# Deploy Data Generator Lambda
DATA_GENERATOR_NAME="${LAMBDA_DATA_GENERATOR_NAME:-sales-data-generator}"
DATA_GENERATOR_DIR="lambda/data-generator"
DATA_GENERATOR_HANDLER="lambda_function.lambda_handler"
DATA_GENERATOR_ROLE="${LAMBDA_ROLE_ARN}"

if [ -z "$DATA_GENERATOR_ROLE" ]; then
    echo -e "${RED}Error: LAMBDA_ROLE_ARN not found in environment${NC}"
    exit 1
fi

deploy_lambda "$DATA_GENERATOR_NAME" "$DATA_GENERATOR_DIR" "$DATA_GENERATOR_HANDLER" "$DATA_GENERATOR_ROLE"

# Set environment variables for data generator
aws lambda update-function-configuration \
    --function-name "$DATA_GENERATOR_NAME" \
    --environment "Variables={S3_RAW_BUCKET=${S3_RAW_BUCKET}}" \
    --profile "$PROFILE" \
    --region "$REGION" > /dev/null

# Deploy Glue Trigger Lambda
TRIGGER_NAME="${LAMBDA_TRIGGER_NAME:-sales-glue-trigger}"
TRIGGER_DIR="lambda/trigger-glue-job"
TRIGGER_HANDLER="lambda_function.lambda_handler"
TRIGGER_ROLE="${LAMBDA_ROLE_ARN}"

deploy_lambda "$TRIGGER_NAME" "$TRIGGER_DIR" "$TRIGGER_HANDLER" "$TRIGGER_ROLE"

# Set environment variables for trigger
GLUE_JOB_NAME="${GLUE_JOB_NAME:-sales-etl-job}"
aws lambda update-function-configuration \
    --function-name "$TRIGGER_NAME" \
    --environment "Variables={GLUE_JOB_NAME=${GLUE_JOB_NAME},S3_CLEAN_BUCKET=${S3_CLEAN_BUCKET}}" \
    --profile "$PROFILE" \
    --region "$REGION" > /dev/null

echo ""
echo -e "${GREEN}========================================${NC}"
echo -e "${GREEN}Lambda Deployment Complete!${NC}"
echo -e "${GREEN}========================================${NC}"
echo ""
echo "Deployed Functions:"
echo "  - $DATA_GENERATOR_NAME"
echo "  - $TRIGGER_NAME"
echo ""
echo -e "${YELLOW}Next Steps:${NC}"
echo "  1. Configure S3 event trigger for $TRIGGER_NAME"
echo "  2. Deploy Glue ETL job"
echo "  3. Test the pipeline"

