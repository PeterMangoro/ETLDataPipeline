#!/bin/bash

# Setup CloudFront Distribution for Dashboard
# This script creates a CloudFront distribution for the S3 dashboard bucket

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
DASHBOARD_BUCKET="${S3_DASHBOARD_BUCKET}"

if [ -z "$DASHBOARD_BUCKET" ]; then
    echo -e "${RED}Error: S3_DASHBOARD_BUCKET not found in environment${NC}"
    exit 1
fi

echo -e "${GREEN}========================================${NC}"
echo -e "${GREEN}Setting up CloudFront Distribution${NC}"
echo -e "${GREEN}========================================${NC}"
echo ""

# Check if distribution already exists
EXISTING_DIST=$(aws cloudfront list-distributions \
    --query "DistributionList.Items[?Comment=='Sales Analytics Dashboard'].Id" \
    --output text \
    --profile "$PROFILE" \
    --region "$REGION" 2>/dev/null)

if [ ! -z "$EXISTING_DIST" ]; then
    echo -e "${YELLOW}CloudFront distribution already exists: $EXISTING_DIST${NC}"
    CLOUDFRONT_DOMAIN=$(aws cloudfront get-distribution \
        --id "$EXISTING_DIST" \
        --profile "$PROFILE" \
        --region "$REGION" \
        --query 'Distribution.DomainName' \
        --output text 2>/dev/null)
    
    echo "  Domain: $CLOUDFRONT_DOMAIN"
    echo "  URL: https://$CLOUDFRONT_DOMAIN"
    exit 0
fi

# Create CloudFront distribution
echo -e "${YELLOW}Creating CloudFront distribution...${NC}"

DIST_CONFIG=$(cat <<EOF
{
    "CallerReference": "$(date +%s)",
    "Comment": "Sales Analytics Dashboard",
    "DefaultRootObject": "index.html",
    "Origins": {
        "Quantity": 1,
        "Items": [{
            "Id": "S3-${DASHBOARD_BUCKET}",
            "DomainName": "${DASHBOARD_BUCKET}.s3.${REGION}.amazonaws.com",
            "S3OriginConfig": {
                "OriginAccessIdentity": ""
            }
        }]
    },
    "DefaultCacheBehavior": {
        "TargetOriginId": "S3-${DASHBOARD_BUCKET}",
        "ViewerProtocolPolicy": "redirect-to-https",
        "AllowedMethods": {
            "Quantity": 2,
            "Items": ["GET", "HEAD"],
            "CachedMethods": {
                "Quantity": 2,
                "Items": ["GET", "HEAD"]
            }
        },
        "ForwardedValues": {
            "QueryString": false,
            "Cookies": {"Forward": "none"}
        },
        "MinTTL": 0,
        "DefaultTTL": 86400,
        "MaxTTL": 31536000,
        "Compress": true
    },
    "CustomErrorResponses": {
        "Quantity": 1,
        "Items": [{
            "ErrorCode": 404,
            "ResponsePagePath": "/index.html",
            "ResponseCode": "200",
            "ErrorCachingMinTTL": 300
        }]
    },
    "Enabled": true,
    "PriceClass": "PriceClass_100"
}
EOF
)

DIST_OUTPUT=$(aws cloudfront create-distribution \
    --distribution-config "$DIST_CONFIG" \
    --profile "$PROFILE" \
    --region "$REGION" 2>&1)

if [ $? -eq 0 ]; then
    DISTRIBUTION_ID=$(echo "$DIST_OUTPUT" | python3 -c "import sys, json; print(json.load(sys.stdin)['Distribution']['Id'])" 2>/dev/null || echo "")
    CLOUDFRONT_DOMAIN=$(echo "$DIST_OUTPUT" | python3 -c "import sys, json; print(json.load(sys.stdin)['Distribution']['DomainName'])" 2>/dev/null || echo "")
    
    echo -e "${GREEN}✓ CloudFront distribution created successfully!${NC}"
    echo ""
    echo "Distribution Details:"
    echo "  ID: $DISTRIBUTION_ID"
    echo "  Domain: $CLOUDFRONT_DOMAIN"
    echo "  HTTPS URL: https://$CLOUDFRONT_DOMAIN"
    echo ""
    echo -e "${YELLOW}⚠️  Note: Distribution deployment takes 15-20 minutes${NC}"
    echo "  Status will change from 'In Progress' to 'Deployed'"
    echo ""
    echo "Check status with:"
    echo "  aws cloudfront get-distribution --id $DISTRIBUTION_ID --query 'Distribution.Status'"
else
    echo -e "${RED}✗ Failed to create CloudFront distribution${NC}"
    echo "$DIST_OUTPUT"
    exit 1
fi

