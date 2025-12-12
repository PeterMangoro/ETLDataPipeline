#!/bin/bash

# AWS Data Pipeline - Phase 1: Infrastructure Setup Script
# This script creates S3 buckets, IAM roles, and basic AWS resources

set -e  # Exit on error

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Load environment variables
if [ -f .env ]; then
    export $(cat .env | grep -v '^#' | xargs)
else
    echo -e "${YELLOW}Warning: .env file not found. Using defaults.${NC}"
fi

# Default values
REGION=${AWS_REGION:-us-east-1}
PROFILE=${AWS_PROFILE:-default}
TIMESTAMP=$(date +%s)
UNIQUE_ID="${USER}-${TIMESTAMP}"

# S3 Bucket names with unique IDs
RAW_BUCKET="${S3_RAW_BUCKET:-sales-raw-data}-${UNIQUE_ID}"
CLEAN_BUCKET="${S3_CLEAN_BUCKET:-sales-clean-data}-${UNIQUE_ID}"
DASHBOARD_BUCKET="${S3_DASHBOARD_BUCKET:-sales-dashboard}-${UNIQUE_ID}"
GLUE_SCRIPTS_BUCKET="${S3_GLUE_SCRIPTS_BUCKET:-sales-glue-scripts}-${UNIQUE_ID}"
ATHENA_RESULTS_BUCKET="${S3_ATHENA_RESULTS_BUCKET:-sales-athena-results}-${UNIQUE_ID}"

echo -e "${GREEN}========================================${NC}"
echo -e "${GREEN}AWS Data Pipeline - Phase 1 Setup${NC}"
echo -e "${GREEN}========================================${NC}"
echo ""
echo "Region: $REGION"
echo "Profile: $PROFILE"
echo "Unique ID: $UNIQUE_ID"
echo ""

# Function to create S3 bucket
create_s3_bucket() {
    local bucket_name=$1
    local bucket_type=$2
    
    echo -e "${YELLOW}Creating S3 bucket: $bucket_name${NC}"
    
    if [ "$REGION" = "us-east-1" ]; then
        aws s3api create-bucket \
            --bucket "$bucket_name" \
            --region "$REGION" \
            --profile "$PROFILE" 2>/dev/null || echo "Bucket may already exist"
    else
        aws s3api create-bucket \
            --bucket "$bucket_name" \
            --region "$REGION" \
            --create-bucket-configuration LocationConstraint="$REGION" \
            --profile "$PROFILE" 2>/dev/null || echo "Bucket may already exist"
    fi
    
    # Enable versioning
    aws s3api put-bucket-versioning \
        --bucket "$bucket_name" \
        --versioning-configuration Status=Enabled \
        --profile "$PROFILE"
    
    # Block public access (except dashboard bucket)
    if [ "$bucket_type" != "dashboard" ]; then
        aws s3api put-public-access-block \
            --bucket "$bucket_name" \
            --public-access-block-configuration \
            "BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true" \
            --profile "$PROFILE"
    fi
    
    echo -e "${GREEN}✓ Bucket created: $bucket_name${NC}"
}

# Create S3 buckets
echo -e "${GREEN}Step 1: Creating S3 buckets...${NC}"
create_s3_bucket "$RAW_BUCKET" "raw"
create_s3_bucket "$CLEAN_BUCKET" "clean"
create_s3_bucket "$DASHBOARD_BUCKET" "dashboard"
create_s3_bucket "$GLUE_SCRIPTS_BUCKET" "scripts"
create_s3_bucket "$ATHENA_RESULTS_BUCKET" "results"

# Create folder structure in buckets
echo -e "${GREEN}Step 2: Creating folder structure...${NC}"
aws s3api put-object --bucket "$RAW_BUCKET" --key "raw/sales/" --profile "$PROFILE" || true
aws s3api put-object --bucket "$CLEAN_BUCKET" --key "clean/sales/" --profile "$PROFILE" || true
aws s3api put-object --bucket "$GLUE_SCRIPTS_BUCKET" --key "scripts/" --profile "$PROFILE" || true
aws s3api put-object --bucket "$ATHENA_RESULTS_BUCKET" --key "query-results/" --profile "$PROFILE" || true

# Configure dashboard bucket for static website hosting
echo -e "${GREEN}Step 3: Configuring dashboard bucket for static website...${NC}"
aws s3 website s3://$DASHBOARD_BUCKET \
    --index-document index.html \
    --error-document index.html \
    --profile "$PROFILE" || true

# Create bucket policy for dashboard (public read access for CloudFront)
echo -e "${GREEN}Step 4: Setting up bucket policies...${NC}"
cat > /tmp/dashboard-bucket-policy.json <<EOF
{
    "Version": "2012-10-17",
    "Statement": [
        {
            "Sid": "PublicReadGetObject",
            "Effect": "Allow",
            "Principal": "*",
            "Action": "s3:GetObject",
            "Resource": "arn:aws:s3:::$DASHBOARD_BUCKET/*"
        }
    ]
}
EOF

aws s3api put-bucket-policy \
    --bucket "$DASHBOARD_BUCKET" \
    --policy file:///tmp/dashboard-bucket-policy.json \
    --profile "$PROFILE" || echo "Policy may already exist"

# Configure CORS for dashboard bucket
cat > /tmp/cors-config.json <<EOF
{
    "CORSRules": [
        {
            "AllowedOrigins": ["*"],
            "AllowedMethods": ["GET", "HEAD"],
            "AllowedHeaders": ["*"],
            "ExposeHeaders": [],
            "MaxAgeSeconds": 3000
        }
    ]
}
EOF

aws s3api put-bucket-cors \
    --bucket "$DASHBOARD_BUCKET" \
    --cors-configuration file:///tmp/cors-config.json \
    --profile "$PROFILE" || echo "CORS may already be configured"

# Create IAM roles
echo -e "${GREEN}Step 5: Creating IAM roles...${NC}"

# Lambda execution role
LAMBDA_ROLE_NAME="SalesPipeline-LambdaExecutionRole-${UNIQUE_ID}"
echo "Creating Lambda execution role: $LAMBDA_ROLE_NAME"

cat > /tmp/lambda-trust-policy.json <<EOF
{
    "Version": "2012-10-17",
    "Statement": [
        {
            "Effect": "Allow",
            "Principal": {
                "Service": "lambda.amazonaws.com"
            },
            "Action": "sts:AssumeRole"
        }
    ]
}
EOF

aws iam create-role \
    --role-name "$LAMBDA_ROLE_NAME" \
    --assume-role-policy-document file:///tmp/lambda-trust-policy.json \
    --profile "$PROFILE" 2>/dev/null || echo "Role may already exist"

# Attach basic Lambda execution policy
aws iam attach-role-policy \
    --role-name "$LAMBDA_ROLE_NAME" \
    --policy-arn arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole \
    --profile "$PROFILE" || echo "Policy may already be attached"

# Create inline policy for Lambda (S3 access, Glue access)
cat > /tmp/lambda-policy.json <<EOF
{
    "Version": "2012-10-17",
    "Statement": [
        {
            "Effect": "Allow",
            "Action": [
                "s3:GetObject",
                "s3:PutObject",
                "s3:ListBucket"
            ],
            "Resource": [
                "arn:aws:s3:::$RAW_BUCKET/*",
                "arn:aws:s3:::$RAW_BUCKET",
                "arn:aws:s3:::$CLEAN_BUCKET/*",
                "arn:aws:s3:::$CLEAN_BUCKET"
            ]
        },
        {
            "Effect": "Allow",
            "Action": [
                "glue:StartJobRun",
                "glue:GetJobRun",
                "glue:GetJob"
            ],
            "Resource": "*"
        }
    ]
}
EOF

aws iam put-role-policy \
    --role-name "$LAMBDA_ROLE_NAME" \
    --policy-name "SalesPipelineLambdaPolicy" \
    --policy-document file:///tmp/lambda-policy.json \
    --profile "$PROFILE" || echo "Policy may already exist"

# Glue service role
GLUE_ROLE_NAME="SalesPipeline-GlueServiceRole-${UNIQUE_ID}"
echo "Creating Glue service role: $GLUE_ROLE_NAME"

cat > /tmp/glue-trust-policy.json <<EOF
{
    "Version": "2012-10-17",
    "Statement": [
        {
            "Effect": "Allow",
            "Principal": {
                "Service": "glue.amazonaws.com"
            },
            "Action": "sts:AssumeRole"
        }
    ]
}
EOF

aws iam create-role \
    --role-name "$GLUE_ROLE_NAME" \
    --assume-role-policy-document file:///tmp/glue-trust-policy.json \
    --profile "$PROFILE" 2>/dev/null || echo "Role may already exist"

# Attach Glue service role policy
aws iam attach-role-policy \
    --role-name "$GLUE_ROLE_NAME" \
    --policy-arn arn:aws:iam::aws:policy/service-role/AWSGlueServiceRole \
    --profile "$PROFILE" || echo "Policy may already be attached"

# Create inline policy for Glue (S3 access, Glue catalog)
cat > /tmp/glue-policy.json <<EOF
{
    "Version": "2012-10-17",
    "Statement": [
        {
            "Effect": "Allow",
            "Action": [
                "s3:GetObject",
                "s3:PutObject",
                "s3:DeleteObject",
                "s3:ListBucket"
            ],
            "Resource": [
                "arn:aws:s3:::$RAW_BUCKET/*",
                "arn:aws:s3:::$RAW_BUCKET",
                "arn:aws:s3:::$CLEAN_BUCKET/*",
                "arn:aws:s3:::$CLEAN_BUCKET",
                "arn:aws:s3:::$GLUE_SCRIPTS_BUCKET/*",
                "arn:aws:s3:::$GLUE_SCRIPTS_BUCKET"
            ]
        },
        {
            "Effect": "Allow",
            "Action": [
                "glue:CreateDatabase",
                "glue:CreateTable",
                "glue:GetDatabase",
                "glue:GetTable",
                "glue:UpdateDatabase",
                "glue:UpdateTable",
                "glue:DeleteDatabase",
                "glue:DeleteTable",
                "glue:GetPartitions",
                "glue:CreatePartition",
                "glue:BatchCreatePartition",
                "glue:GetPartition",
                "glue:BatchGetPartition",
                "glue:UpdatePartition",
                "glue:DeletePartition",
                "glue:BatchDeletePartition"
            ],
            "Resource": "*"
        }
    ]
}
EOF

aws iam put-role-policy \
    --role-name "$GLUE_ROLE_NAME" \
    --policy-name "SalesPipelineGluePolicy" \
    --policy-document file:///tmp/glue-policy.json \
    --profile "$PROFILE" || echo "Policy may already exist"

# Save configuration to file
echo -e "${GREEN}Step 6: Saving configuration...${NC}"
cat > .env.created <<EOF
# AWS Resources Created - $(date)
AWS_REGION=$REGION
AWS_PROFILE=$PROFILE
UNIQUE_ID=$UNIQUE_ID

# S3 Buckets
S3_RAW_BUCKET=$RAW_BUCKET
S3_CLEAN_BUCKET=$CLEAN_BUCKET
S3_DASHBOARD_BUCKET=$DASHBOARD_BUCKET
S3_GLUE_SCRIPTS_BUCKET=$GLUE_SCRIPTS_BUCKET
S3_ATHENA_RESULTS_BUCKET=$ATHENA_RESULTS_BUCKET

# IAM Roles
LAMBDA_ROLE_NAME=$LAMBDA_ROLE_NAME
LAMBDA_ROLE_ARN=arn:aws:iam::$(aws sts get-caller-identity --profile $PROFILE --query Account --output text):role/$LAMBDA_ROLE_NAME
GLUE_ROLE_NAME=$GLUE_ROLE_NAME
GLUE_ROLE_ARN=arn:aws:iam::$(aws sts get-caller-identity --profile $PROFILE --query Account --output text):role/$GLUE_ROLE_NAME
EOF

echo ""
echo -e "${GREEN}========================================${NC}"
echo -e "${GREEN}Phase 1 Setup Complete!${NC}"
echo -e "${GREEN}========================================${NC}"
echo ""
echo "Created Resources:"
echo "  S3 Buckets:"
echo "    - Raw Data: $RAW_BUCKET"
echo "    - Clean Data: $CLEAN_BUCKET"
echo "    - Dashboard: $DASHBOARD_BUCKET"
echo "    - Glue Scripts: $GLUE_SCRIPTS_BUCKET"
echo "    - Athena Results: $ATHENA_RESULTS_BUCKET"
echo ""
echo "  IAM Roles:"
echo "    - Lambda: $LAMBDA_ROLE_NAME"
echo "    - Glue: $GLUE_ROLE_NAME"
echo ""
echo "Configuration saved to: .env.created"
echo ""
echo -e "${YELLOW}Next Steps:${NC}"
echo "  1. Review the created resources in AWS Console"
echo "  2. Copy values from .env.created to your .env file"
echo "  3. Proceed to Phase 2: Data Pipeline Backend (ETL)"
echo ""

