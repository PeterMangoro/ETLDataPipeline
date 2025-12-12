#!/bin/bash
# Setup API Gateway for Analytics API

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
API_NAME="sales-analytics-api-${UNIQUE_ID}"

echo -e "${GREEN}========================================${NC}"
echo -e "${GREEN}Setting up API Gateway${NC}"
echo -e "${GREEN}========================================${NC}"
echo ""

# Get Lambda function ARN
echo -e "${YELLOW}Step 1: Getting Lambda function ARN...${NC}"
LAMBDA_ARN=$(aws lambda get-function --function-name "$FUNCTION_NAME" --query 'Configuration.FunctionArn' --output text --profile "$PROFILE" --region "$REGION" 2>/dev/null || echo "")

if [ -z "$LAMBDA_ARN" ]; then
    echo -e "${RED}Error: Lambda function not found: $FUNCTION_NAME${NC}"
    echo "Please run scripts/deploy-analytics-api.sh first"
    exit 1
fi

# Check if API already exists
EXISTING_API_ID=$(aws apigateway get-rest-apis --query "items[?name=='$API_NAME'].id" --output text --profile "$PROFILE" --region "$REGION" 2>/dev/null || echo "")

if [ ! -z "$EXISTING_API_ID" ] && [ "$EXISTING_API_ID" != "None" ]; then
    echo -e "${YELLOW}Step 2: Using existing API Gateway...${NC}"
    API_ID="$EXISTING_API_ID"
else
    echo -e "${YELLOW}Step 2: Creating REST API...${NC}"
    API_ID=$(aws apigateway create-rest-api \
        --name "$API_NAME" \
        --description "Sales Analytics API" \
        --endpoint-configuration types=REGIONAL \
        --query 'id' \
        --output text \
        --profile "$PROFILE" \
        --region "$REGION")
fi

echo "  API ID: $API_ID"

# Get root resource
echo -e "${YELLOW}Step 3: Getting root resource...${NC}"
ROOT_ID=$(aws apigateway get-resources --rest-api-id "$API_ID" --query 'items[?path==`/`].id' --output text --profile "$PROFILE" --region "$REGION")

# Check if /analytics resource exists
EXISTING_RESOURCE_ID=$(aws apigateway get-resources --rest-api-id "$API_ID" --query "items[?path=='/analytics'].id" --output text --profile "$PROFILE" --region "$REGION" 2>/dev/null || echo "")

if [ ! -z "$EXISTING_RESOURCE_ID" ] && [ "$EXISTING_RESOURCE_ID" != "None" ]; then
    echo -e "${YELLOW}Step 4: Using existing /analytics resource...${NC}"
    RESOURCE_ID="$EXISTING_RESOURCE_ID"
else
    echo -e "${YELLOW}Step 4: Creating /analytics resource...${NC}"
    RESOURCE_ID=$(aws apigateway create-resource \
        --rest-api-id "$API_ID" \
        --parent-id "$ROOT_ID" \
        --path-part "analytics" \
        --query 'id' \
        --output text \
        --profile "$PROFILE" \
        --region "$REGION")
fi

# Create GET method
echo -e "${YELLOW}Step 5: Creating GET method...${NC}"
aws apigateway put-method \
    --rest-api-id "$API_ID" \
    --resource-id "$RESOURCE_ID" \
    --http-method GET \
    --authorization-type NONE \
    --profile "$PROFILE" \
    --region "$REGION" 2>/dev/null || echo "  Method already exists"

# Set up Lambda integration
echo -e "${YELLOW}Step 6: Setting up Lambda integration...${NC}"
aws apigateway put-integration \
    --rest-api-id "$API_ID" \
    --resource-id "$RESOURCE_ID" \
    --http-method GET \
    --type AWS_PROXY \
    --integration-http-method POST \
    --uri "arn:aws:apigateway:${REGION}:lambda:path/2015-03-31/functions/${LAMBDA_ARN}/invocations" \
    --profile "$PROFILE" \
    --region "$REGION" > /dev/null

# Add OPTIONS method for CORS
echo -e "${YELLOW}Step 7: Setting up CORS...${NC}"
aws apigateway put-method \
    --rest-api-id "$API_ID" \
    --resource-id "$RESOURCE_ID" \
    --http-method OPTIONS \
    --authorization-type NONE \
    --profile "$PROFILE" \
    --region "$REGION" 2>/dev/null || echo "  OPTIONS method already exists"

aws apigateway put-integration \
    --rest-api-id "$API_ID" \
    --resource-id "$RESOURCE_ID" \
    --http-method OPTIONS \
    --type MOCK \
    --integration-http-method OPTIONS \
    --request-templates '{"application/json":"{\"statusCode\":200}"}' \
    --profile "$PROFILE" \
    --region "$REGION" 2>/dev/null || echo "  OPTIONS integration already exists"

aws apigateway put-method-response \
    --rest-api-id "$API_ID" \
    --resource-id "$RESOURCE_ID" \
    --http-method OPTIONS \
    --status-code 200 \
    --response-parameters "method.response.header.Access-Control-Allow-Origin=false,method.response.header.Access-Control-Allow-Headers=false,method.response.header.Access-Control-Allow-Methods=false" \
    --profile "$PROFILE" \
    --region "$REGION" 2>/dev/null || echo "  OPTIONS method response exists"

aws apigateway put-integration-response \
    --rest-api-id "$API_ID" \
    --resource-id "$RESOURCE_ID" \
    --http-method OPTIONS \
    --status-code 200 \
    --response-parameters '{"method.response.header.Access-Control-Allow-Origin":"'"'"'*'"'"'","method.response.header.Access-Control-Allow-Headers":"'"'"'Content-Type,X-Amz-Date,Authorization,X-Api-Key'"'"'","method.response.header.Access-Control-Allow-Methods":"'"'"'GET,OPTIONS'"'"'"}' \
    --profile "$PROFILE" \
    --region "$REGION" 2>/dev/null || echo "  OPTIONS integration response exists"

# Add CORS headers to GET method response
aws apigateway put-method-response \
    --rest-api-id "$API_ID" \
    --resource-id "$RESOURCE_ID" \
    --http-method GET \
    --status-code 200 \
    --response-parameters "method.response.header.Access-Control-Allow-Origin=false" \
    --profile "$PROFILE" \
    --region "$REGION" 2>/dev/null || echo "  GET method response exists"

# Deploy API
echo -e "${YELLOW}Step 8: Deploying API...${NC}"
DEPLOYMENT_ID=$(aws apigateway create-deployment \
    --rest-api-id "$API_ID" \
    --stage-name "prod" \
    --query 'id' \
    --output text \
    --profile "$PROFILE" \
    --region "$REGION" 2>/dev/null || echo "Deployment exists")

# Grant API Gateway permission to invoke Lambda
echo -e "${YELLOW}Step 9: Granting API Gateway permission to invoke Lambda...${NC}"
aws lambda add-permission \
    --function-name "$FUNCTION_NAME" \
    --statement-id "apigateway-invoke-$(date +%s)" \
    --action lambda:InvokeFunction \
    --principal apigateway.amazonaws.com \
    --source-arn "arn:aws:execute-api:${REGION}:*:${API_ID}/*/*" \
    --profile "$PROFILE" \
    --region "$REGION" 2>/dev/null || echo "  Permission may already exist"

API_URL="https://${API_ID}.execute-api.${REGION}.amazonaws.com/prod/analytics"

echo ""
echo -e "${GREEN}========================================${NC}"
echo -e "${GREEN}API Gateway Setup Complete!${NC}"
echo -e "${GREEN}========================================${NC}"
echo ""
echo "API Details:"
echo "  API Name: $API_NAME"
echo "  API ID: $API_ID"
echo "  API URL: $API_URL"
echo ""
echo -e "${YELLOW}Next Steps:${NC}"
echo "1. Update frontend/nuxt.config.ts with:"
echo "   apiBaseUrl: '$API_URL'"
echo ""
echo "2. Or set environment variable:"
echo "   export API_BASE_URL='$API_URL'"
echo ""
echo "3. Redeploy frontend:"
echo "   bash scripts/deploy-frontend.sh"
echo ""
echo "4. Test the API:"
echo "   curl '$API_URL'"

