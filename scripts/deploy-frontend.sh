#!/bin/bash

# Deploy Nuxt 4 Frontend to S3 and CloudFront
# This script builds the frontend and deploys it to S3, then invalidates CloudFront cache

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
echo -e "${GREEN}Deploying Frontend to CloudFront${NC}"
echo -e "${GREEN}========================================${NC}"
echo ""

# Step 1: Build Nuxt 4 for production
echo -e "${YELLOW}Step 1: Building Nuxt 4 application...${NC}"
cd frontend

# Install dependencies if needed
if [ ! -d "node_modules" ]; then
    echo "  Installing dependencies..."
    npm install
fi

# Type check (optional, but good practice)
echo "  Running type check..."
npm run typecheck || echo "  ⚠️  Type check warnings (continuing...)"

# Build for production (static generation)
echo "  Building for production..."
npm run build

# Verify build output
if [ ! -d ".output/public" ]; then
    echo -e "${RED}✗ Build failed - .output/public not found${NC}"
    exit 1
fi

echo -e "${GREEN}  ✓ Build completed successfully${NC}"
echo ""

# Step 2: Upload to S3
echo -e "${YELLOW}Step 2: Uploading to S3...${NC}"
cd ..

aws s3 sync frontend/.output/public/ \
    "s3://${DASHBOARD_BUCKET}/" \
    --delete \
    --cache-control "public, max-age=3600" \
    --exclude "*.html" \
    --profile "$PROFILE" \
    --region "$REGION"

# Upload HTML files with no cache
aws s3 sync frontend/.output/public/ \
    "s3://${DASHBOARD_BUCKET}/" \
    --cache-control "public, max-age=0, must-revalidate" \
    --include "*.html" \
    --profile "$PROFILE" \
    --region "$REGION"

echo -e "${GREEN}  ✓ Files uploaded to S3${NC}"
echo ""

# Step 3: Invalidate CloudFront cache
echo -e "${YELLOW}Step 3: Invalidating CloudFront cache...${NC}"

# Get CloudFront distribution ID
DISTRIBUTION_ID=$(aws cloudfront list-distributions \
    --query "DistributionList.Items[?Comment=='Sales Analytics Dashboard' || contains(Aliases.Items, '${DASHBOARD_BUCKET}')].Id" \
    --output text \
    --profile "$PROFILE" \
    --region "$REGION" 2>/dev/null | head -1)

if [ -z "$DISTRIBUTION_ID" ]; then
    echo -e "${YELLOW}  ⚠️  CloudFront distribution not found${NC}"
    echo "  Creating CloudFront distribution..."
    
    # Create CloudFront distribution
    DISTRIBUTION_OUTPUT=$(aws cloudfront create-distribution \
        --distribution-config "{
            \"CallerReference\": \"$(date +%s)\",
            \"Comment\": \"Sales Analytics Dashboard\",
            \"DefaultRootObject\": \"index.html\",
            \"Origins\": {
                \"Quantity\": 1,
                \"Items\": [{
                    \"Id\": \"S3-${DASHBOARD_BUCKET}\",
                    \"DomainName\": \"${DASHBOARD_BUCKET}.s3.${REGION}.amazonaws.com\",
                    \"S3OriginConfig\": {
                        \"OriginAccessIdentity\": \"\"
                    }
                }]
            },
            \"DefaultCacheBehavior\": {
                \"TargetOriginId\": \"S3-${DASHBOARD_BUCKET}\",
                \"ViewerProtocolPolicy\": \"redirect-to-https\",
                \"AllowedMethods\": {
                    \"Quantity\": 2,
                    \"Items\": [\"GET\", \"HEAD\"],
                    \"CachedMethods\": {
                        \"Quantity\": 2,
                        \"Items\": [\"GET\", \"HEAD\"]
                    }
                },
                \"ForwardedValues\": {
                    \"QueryString\": false,
                    \"Cookies\": {\"Forward\": \"none\"}
                },
                \"MinTTL\": 0,
                \"DefaultTTL\": 86400,
                \"MaxTTL\": 31536000,
                \"Compress\": true
            },
            \"CustomErrorResponses\": {
                \"Quantity\": 1,
                \"Items\": [{
                    \"ErrorCode\": 404,
                    \"ResponsePagePath\": \"/index.html\",
                    \"ResponseCode\": \"200\",
                    \"ErrorCachingMinTTL\": 300
                }]
            },
            \"Enabled\": true,
            \"PriceClass\": \"PriceClass_100\"
        }" \
        --profile "$PROFILE" \
        --region "$REGION" 2>&1)
    
    if [ $? -eq 0 ]; then
        DISTRIBUTION_ID=$(echo "$DISTRIBUTION_OUTPUT" | python3 -c "import sys, json; print(json.load(sys.stdin)['Distribution']['Id'])" 2>/dev/null || echo "")
        CLOUDFRONT_DOMAIN=$(echo "$DISTRIBUTION_OUTPUT" | python3 -c "import sys, json; print(json.load(sys.stdin)['Distribution']['DomainName'])" 2>/dev/null || echo "")
        
        if [ ! -z "$DISTRIBUTION_ID" ]; then
            echo -e "${GREEN}  ✓ CloudFront distribution created${NC}"
            echo "  Distribution ID: $DISTRIBUTION_ID"
            echo "  Domain: $CLOUDFRONT_DOMAIN"
            echo ""
            echo -e "${YELLOW}  ⚠️  Distribution deployment takes 15-20 minutes${NC}"
            echo "  URL will be: https://$CLOUDFRONT_DOMAIN"
        fi
    else
        echo -e "${RED}  ✗ Failed to create CloudFront distribution${NC}"
        echo "$DISTRIBUTION_OUTPUT"
    fi
else
    echo "  Distribution ID: $DISTRIBUTION_ID"
    
    # Create cache invalidation
    INVALIDATION_ID=$(aws cloudfront create-invalidation \
        --distribution-id "$DISTRIBUTION_ID" \
        --paths "/*" \
        --profile "$PROFILE" \
        --region "$REGION" \
        --query 'Invalidation.Id' \
        --output text 2>/dev/null)
    
    if [ ! -z "$INVALIDATION_ID" ]; then
        echo -e "${GREEN}  ✓ Cache invalidation created: $INVALIDATION_ID${NC}"
        echo "  ⏳ Cache invalidation takes ~5-10 minutes"
    fi
    
    # Get CloudFront domain
    CLOUDFRONT_DOMAIN=$(aws cloudfront get-distribution \
        --id "$DISTRIBUTION_ID" \
        --profile "$PROFILE" \
        --region "$REGION" \
        --query 'Distribution.DomainName' \
        --output text 2>/dev/null)
fi

echo ""
echo -e "${GREEN}========================================${NC}"
echo -e "${GREEN}Deployment Complete!${NC}"
echo -e "${GREEN}========================================${NC}"
echo ""
echo "Deployment Summary:"
echo "  S3 Bucket: $DASHBOARD_BUCKET"
if [ ! -z "$DISTRIBUTION_ID" ]; then
    echo "  CloudFront Distribution: $DISTRIBUTION_ID"
fi
if [ ! -z "$CLOUDFRONT_DOMAIN" ]; then
    echo "  HTTPS URL: https://$CLOUDFRONT_DOMAIN"
    echo ""
    echo -e "${GREEN}Your dashboard is available at:${NC}"
    echo -e "${GREEN}  https://$CLOUDFRONT_DOMAIN${NC}"
fi
echo ""

