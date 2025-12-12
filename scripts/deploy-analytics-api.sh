#!/bin/bash
# Deploy Analytics API Lambda Function

set -e

# Colors
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
RED='\033[0;31m'
NC='\033[0m'

# Load environment
if [ -f .env.created ]; then
    source .env.created
elif [ -f .env ]; then
    source .env
else
    echo -e "${RED}Error: No .env file found${NC}"
    exit 1
fi

REGION=${AWS_REGION:-us-east-1}
PROFILE=${AWS_PROFILE:-default}
FUNCTION_NAME="sales-analytics-api-${UNIQUE_ID}"
LAMBDA_ROLE_NAME="SalesPipeline-LambdaExecutionRole-${UNIQUE_ID}"

echo -e "${GREEN}========================================${NC}"
echo -e "${GREEN}Deploying Analytics API Lambda${NC}"
echo -e "${GREEN}========================================${NC}"
echo ""

# Get role ARN
ROLE_ARN=$(aws iam get-role --role-name "$LAMBDA_ROLE_NAME" --query 'Role.Arn' --output text --profile "$PROFILE" --region "$REGION" 2>/dev/null || echo "")

if [ -z "$ROLE_ARN" ]; then
    echo -e "${RED}Error: Lambda role not found: $LAMBDA_ROLE_NAME${NC}"
    exit 1
fi

echo -e "${YELLOW}Step 1: Creating deployment package...${NC}"
# Create deployment package
cd lambda/analytics-api
rm -f function.zip
zip -r function.zip . -x "*.pyc" "__pycache__/*" "*.zip" "*.git*" > /dev/null
cd ../..

# Deploy or update function
if aws lambda get-function --function-name "$FUNCTION_NAME" --profile "$PROFILE" --region "$REGION" &>/dev/null; then
    echo -e "${YELLOW}Step 2: Updating existing function...${NC}"
    aws lambda update-function-code \
        --function-name "$FUNCTION_NAME" \
        --zip-file fileb://lambda/analytics-api/function.zip \
        --profile "$PROFILE" \
        --region "$REGION" > /dev/null
    
    echo -e "${YELLOW}Step 3: Updating function configuration...${NC}"
    aws lambda update-function-configuration \
        --function-name "$FUNCTION_NAME" \
        --environment "Variables={
            ATHENA_DATABASE=sales_analytics,
            ATHENA_WORKGROUP=primary,
            ATHENA_RESULTS_BUCKET=${S3_ATHENA_RESULTS_BUCKET}
        }" \
        --timeout 60 \
        --memory-size 256 \
        --profile "$PROFILE" \
        --region "$REGION" > /dev/null
else
    echo -e "${YELLOW}Step 2: Creating new function...${NC}"
    aws lambda create-function \
        --function-name "$FUNCTION_NAME" \
        --runtime python3.11 \
        --role "$ROLE_ARN" \
        --handler lambda_function.lambda_handler \
        --zip-file fileb://lambda/analytics-api/function.zip \
        --environment "Variables={
            ATHENA_DATABASE=sales_analytics,
            ATHENA_WORKGROUP=primary,
            ATHENA_RESULTS_BUCKET=${S3_ATHENA_RESULTS_BUCKET}
        }" \
        --timeout 60 \
        --memory-size 256 \
        --profile "$PROFILE" \
        --region "$REGION" > /dev/null
fi

# Add Athena permissions to Lambda role
echo -e "${YELLOW}Step 4: Adding Athena permissions to Lambda role...${NC}"
cat > /tmp/athena-policy.json <<EOF
{
    "Version": "2012-10-17",
    "Statement": [
        {
            "Effect": "Allow",
            "Action": [
                "athena:StartQueryExecution",
                "athena:GetQueryExecution",
                "athena:GetQueryResults",
                "athena:StopQueryExecution"
            ],
            "Resource": "*"
        },
        {
            "Effect": "Allow",
            "Action": [
                "glue:GetDatabase",
                "glue:GetTable"
            ],
            "Resource": "*"
        },
        {
            "Effect": "Allow",
            "Action": [
                "s3:GetObject",
                "s3:PutObject"
            ],
            "Resource": "arn:aws:s3:::${S3_ATHENA_RESULTS_BUCKET}/*"
        }
    ]
}
EOF

aws iam put-role-policy \
    --role-name "$LAMBDA_ROLE_NAME" \
    --policy-name "AthenaAccessPolicy" \
    --policy-document file:///tmp/athena-policy.json \
    --profile "$PROFILE" 2>/dev/null || echo -e "${YELLOW}Policy may already exist${NC}"

rm -f /tmp/athena-policy.json lambda/analytics-api/function.zip

echo ""
echo -e "${GREEN}✓ Analytics API Lambda deployed successfully!${NC}"
echo ""
echo "Function Details:"
echo "  Name: $FUNCTION_NAME"
echo "  Runtime: Python 3.11"
echo "  Timeout: 60 seconds"
echo "  Memory: 256 MB"
echo ""
echo "Next step: Run scripts/setup-api-gateway.sh to create API Gateway"

