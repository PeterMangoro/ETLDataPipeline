#!/bin/bash

# Fix CloudFront Access Denied Error
# This script creates an Origin Access Identity (OAI) and updates the CloudFront distribution
# to use it, then updates the S3 bucket policy to allow the OAI to access the bucket.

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
DISTRIBUTION_ID="${CLOUDFRONT_DISTRIBUTION_ID:-E3MGN0JOK5KO9G}"

if [ -z "$DASHBOARD_BUCKET" ]; then
    echo -e "${RED}Error: S3_DASHBOARD_BUCKET not found in environment${NC}"
    exit 1
fi

echo -e "${GREEN}========================================${NC}"
echo -e "${GREEN}Fixing CloudFront Access Denied Error${NC}"
echo -e "${GREEN}========================================${NC}"
echo ""

# Step 1: Get current distribution config
echo -e "${YELLOW}Step 1: Getting current CloudFront distribution configuration...${NC}"
DIST_CONFIG=$(aws cloudfront get-distribution-config \
    --id "$DISTRIBUTION_ID" \
    --profile "$PROFILE" \
    --region "$REGION" \
    --output json)

ETAG=$(echo "$DIST_CONFIG" | python3 -c "import sys, json; print(json.load(sys.stdin)['ETag'])" 2>/dev/null)
CURRENT_CONFIG=$(echo "$DIST_CONFIG" | python3 -c "import sys, json; print(json.dumps(json.load(sys.stdin)['DistributionConfig']))" 2>/dev/null)

if [ -z "$ETAG" ] || [ -z "$CURRENT_CONFIG" ]; then
    echo -e "${RED}Error: Failed to get distribution configuration${NC}"
    exit 1
fi

echo -e "${GREEN}✓ Retrieved distribution configuration${NC}"
echo ""

# Step 2: Check if OAI already exists
echo -e "${YELLOW}Step 2: Checking for existing Origin Access Identity...${NC}"
OAI_ID=$(aws cloudfront list-cloud-front-origin-access-identities \
    --profile "$PROFILE" \
    --region "$REGION" \
    --query "CloudFrontOriginAccessIdentityList.Items[?Comment=='Sales Dashboard OAI'].Id" \
    --output text 2>/dev/null || echo "")

if [ -z "$OAI_ID" ] || [ "$OAI_ID" == "None" ]; then
    # Create new OAI
    echo -e "${YELLOW}Creating new Origin Access Identity...${NC}"
    OAI_OUTPUT=$(aws cloudfront create-cloud-front-origin-access-identity \
        --cloud-front-origin-access-identity-config \
        "CallerReference=$(date +%s),Comment=Sales Dashboard OAI" \
        --profile "$PROFILE" \
        --region "$REGION" \
        --output json 2>&1)
    
    if [ $? -eq 0 ]; then
        OAI_ID=$(echo "$OAI_OUTPUT" | python3 -c "import sys, json; print(json.load(sys.stdin)['CloudFrontOriginAccessIdentity']['Id'])" 2>/dev/null)
        OAI_S3_CANONICAL=$(echo "$OAI_OUTPUT" | python3 -c "import sys, json; print(json.load(sys.stdin)['CloudFrontOriginAccessIdentity']['S3CanonicalUserId'])" 2>/dev/null)
        echo -e "${GREEN}✓ Created OAI: $OAI_ID${NC}"
    else
        echo -e "${RED}Error: Failed to create OAI${NC}"
        echo "$OAI_OUTPUT"
        exit 1
    fi
else
    echo -e "${GREEN}✓ Found existing OAI: $OAI_ID${NC}"
    # Get OAI details
    OAI_DETAILS=$(aws cloudfront get-cloud-front-origin-access-identity \
        --id "$OAI_ID" \
        --profile "$PROFILE" \
        --region "$REGION" \
        --output json 2>/dev/null)
    OAI_S3_CANONICAL=$(echo "$OAI_DETAILS" | python3 -c "import sys, json; print(json.load(sys.stdin)['CloudFrontOriginAccessIdentity']['S3CanonicalUserId'])" 2>/dev/null)
fi

OAI_ARN="origin-access-identity/cloudfront/$OAI_ID"
echo "  OAI ARN: $OAI_ARN"
echo ""

# Step 3: Update CloudFront distribution config
echo -e "${YELLOW}Step 3: Updating CloudFront distribution to use OAI...${NC}"

# Save current config to temp file
TEMP_CONFIG_IN="/tmp/cloudfront-config-in-$$.json"
TEMP_CONFIG_OUT="/tmp/cloudfront-config-out-$$.json"
echo "$CURRENT_CONFIG" > "$TEMP_CONFIG_IN"

# Use Python to update the JSON config
python3 <<PYTHON_SCRIPT
import sys
import json

with open("$TEMP_CONFIG_IN", "r") as f:
    config = json.load(f)

oai_id = "$OAI_ID"

# Update the origin to use OAI
if 'Origins' in config and 'Items' in config['Origins']:
    for origin in config['Origins']['Items']:
        if 'S3OriginConfig' in origin:
            origin['S3OriginConfig']['OriginAccessIdentity'] = f"origin-access-identity/cloudfront/{oai_id}"

with open("$TEMP_CONFIG_OUT", "w") as f:
    json.dump(config, f)
PYTHON_SCRIPT

if [ ! -f "$TEMP_CONFIG_OUT" ]; then
    echo -e "${RED}Error: Failed to update distribution configuration${NC}"
    rm -f "$TEMP_CONFIG_IN"
    exit 1
fi

TEMP_CONFIG="$TEMP_CONFIG_OUT"
rm -f "$TEMP_CONFIG_IN"

# Update the distribution
echo -e "${YELLOW}Updating CloudFront distribution (this may take a moment)...${NC}"
UPDATE_OUTPUT=$(aws cloudfront update-distribution \
    --id "$DISTRIBUTION_ID" \
    --distribution-config "file://$TEMP_CONFIG" \
    --if-match "$ETAG" \
    --profile "$PROFILE" \
    --region "$REGION" \
    --output json 2>&1)

if [ $? -eq 0 ]; then
    echo -e "${GREEN}✓ CloudFront distribution updated successfully!${NC}"
    echo ""
    echo -e "${YELLOW}⚠️  Note: Distribution update takes 15-20 minutes to deploy${NC}"
else
    echo -e "${RED}Error: Failed to update distribution${NC}"
    echo "$UPDATE_OUTPUT"
    rm -f "$TEMP_CONFIG" "$TEMP_CONFIG_OUT"
    exit 1
fi

rm -f "$TEMP_CONFIG" "$TEMP_CONFIG_OUT"
echo ""

# Step 4: Update S3 bucket policy
echo -e "${YELLOW}Step 4: Updating S3 bucket policy to allow OAI access...${NC}"

BUCKET_POLICY=$(cat <<EOF
{
    "Version": "2012-10-17",
    "Statement": [
        {
            "Sid": "AllowCloudFrontOAI",
            "Effect": "Allow",
            "Principal": {
                "AWS": "arn:aws:iam::cloudfront:user/CloudFront Origin Access Identity $OAI_ID"
            },
            "Action": "s3:GetObject",
            "Resource": "arn:aws:s3:::$DASHBOARD_BUCKET/*"
        }
    ]
}
EOF
)

echo "$BUCKET_POLICY" > /tmp/bucket-policy-$$.json

POLICY_OUTPUT=$(aws s3api put-bucket-policy \
    --bucket "$DASHBOARD_BUCKET" \
    --policy "file:///tmp/bucket-policy-$$.json" \
    --profile "$PROFILE" \
    --region "$REGION" 2>&1)

if [ $? -eq 0 ]; then
    echo -e "${GREEN}✓ S3 bucket policy updated successfully!${NC}"
else
    echo -e "${YELLOW}Warning: Failed to update bucket policy${NC}"
    echo "$POLICY_OUTPUT"
    echo ""
    echo "You may need to disable 'Block Public Access' temporarily or update the policy manually."
fi

rm -f /tmp/bucket-policy-$$.json
echo ""

# Step 5: Summary
echo -e "${GREEN}========================================${NC}"
echo -e "${GREEN}Fix Complete!${NC}"
echo -e "${GREEN}========================================${NC}"
echo ""
echo "Summary:"
echo "  ✓ Origin Access Identity: $OAI_ID"
echo "  ✓ CloudFront Distribution: $DISTRIBUTION_ID"
echo "  ✓ S3 Bucket: $DASHBOARD_BUCKET"
echo ""
echo -e "${YELLOW}Next Steps:${NC}"
echo "  1. Wait 15-20 minutes for CloudFront distribution to deploy"
echo "  2. Check status: aws cloudfront get-distribution --id $DISTRIBUTION_ID --query 'Distribution.Status'"
echo "  3. Once deployed, your CloudFront URL should work:"
echo "     https://$(aws cloudfront get-distribution --id "$DISTRIBUTION_ID" --query 'Distribution.DomainName' --output text --profile "$PROFILE" --region "$REGION")"
echo ""
echo "To check deployment status:"
echo "  aws cloudfront get-distribution --id $DISTRIBUTION_ID --query 'Distribution.Status' --profile $PROFILE --region $REGION"
echo ""

