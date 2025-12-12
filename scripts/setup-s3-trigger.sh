#!/bin/bash

# Configure S3 event trigger for Lambda function
# This script sets up S3 bucket notification to trigger Lambda when CSV files are uploaded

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
echo -e "${GREEN}Configuring S3 Event Trigger${NC}"
echo -e "${GREEN}========================================${NC}"
echo ""

RAW_BUCKET="${S3_RAW_BUCKET}"
TRIGGER_LAMBDA="${LAMBDA_TRIGGER_NAME:-sales-glue-trigger}"

if [ -z "$RAW_BUCKET" ]; then
    echo -e "${RED}Error: S3_RAW_BUCKET not found in environment${NC}"
    exit 1
fi

# Get Lambda function ARN
echo -e "${YELLOW}Step 1: Getting Lambda function ARN...${NC}"
LAMBDA_ARN=$(aws lambda get-function \
    --function-name "$TRIGGER_LAMBDA" \
    --profile "$PROFILE" \
    --region "$REGION" \
    --query 'Configuration.FunctionArn' \
    --output text 2>/dev/null)

if [ -z "$LAMBDA_ARN" ]; then
    echo -e "${RED}Error: Lambda function $TRIGGER_LAMBDA not found${NC}"
    echo "Please deploy Lambda functions first using ./scripts/deploy-lambda.sh"
    exit 1
fi

echo -e "${GREEN}  ✓ Found Lambda: $LAMBDA_ARN${NC}"

# Add permission for S3 to invoke Lambda
echo -e "${YELLOW}Step 2: Adding S3 invoke permission to Lambda...${NC}"
aws lambda add-permission \
    --function-name "$TRIGGER_LAMBDA" \
    --principal s3.amazonaws.com \
    --statement-id "s3-trigger-$(date +%s)" \
    --action "lambda:InvokeFunction" \
    --source-arn "arn:aws:s3:::$RAW_BUCKET" \
    --profile "$PROFILE" \
    --region "$REGION" 2>/dev/null || echo "  Permission may already exist"

echo -e "${GREEN}  ✓ Lambda permission configured${NC}"

# Create S3 bucket notification configuration
echo -e "${YELLOW}Step 3: Configuring S3 bucket notification...${NC}"
ACCOUNT_ID=$(aws sts get-caller-identity --profile "$PROFILE" --query Account --output text)

cat > /tmp/s3-notification-config.json <<EOF
{
    "LambdaFunctionConfigurations": [
        {
            "Id": "TriggerGlueJobOnCSVUpload",
            "LambdaFunctionArn": "${LAMBDA_ARN}",
            "Events": ["s3:ObjectCreated:*"],
            "Filter": {
                "Key": {
                    "FilterRules": [
                        {
                            "Name": "prefix",
                            "Value": "raw/sales/"
                        },
                        {
                            "Name": "suffix",
                            "Value": ".csv"
                        }
                    ]
                }
            }
        }
    ]
}
EOF

aws s3api put-bucket-notification-configuration \
    --bucket "$RAW_BUCKET" \
    --notification-configuration file:///tmp/s3-notification-config.json \
    --profile "$PROFILE" \
    --region "$REGION"

echo -e "${GREEN}  ✓ S3 notification configured${NC}"

# Clean up
rm -f /tmp/s3-notification-config.json

echo ""
echo -e "${GREEN}========================================${NC}"
echo -e "${GREEN}S3 Trigger Configuration Complete!${NC}"
echo -e "${GREEN}========================================${NC}"
echo ""
echo "Configuration:"
echo "  Bucket: $RAW_BUCKET"
echo "  Trigger: Upload CSV files to raw/sales/"
echo "  Lambda: $TRIGGER_LAMBDA"
echo ""
echo -e "${YELLOW}Test the pipeline:${NC}"
echo "  1. Generate sample data: aws lambda invoke --function-name sales-data-generator --payload '{\"num_records\":100}' response.json"
echo "  2. Check CloudWatch logs for Lambda execution"
echo "  3. Check Glue console for job run status"

