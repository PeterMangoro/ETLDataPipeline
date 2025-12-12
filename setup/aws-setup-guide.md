# AWS Data Pipeline - Setup Guide

## Phase 1: Core AWS Infrastructure Setup

This guide walks you through setting up the foundational AWS resources for the E-Commerce Sales Analytics Pipeline.

## Prerequisites

1. **AWS Account**: You need an active AWS account with appropriate permissions
2. **AWS CLI**: Install and configure AWS CLI
   ```bash
   aws --version
   aws configure
   ```
3. **IAM Permissions**: Your AWS user/role needs permissions for:
   - S3 (create buckets, set policies)
   - IAM (create roles and policies)
   - CloudFront (for Phase 5)

## Step-by-Step Setup

### Option 1: Automated Setup (Recommended)

1. **Copy environment template**:
   ```bash
   cp .env.example .env
   ```

2. **Edit `.env` file** with your preferences:
   ```bash
   AWS_REGION=us-east-1
   AWS_PROFILE=default
   ```

3. **Run the setup script**:
   ```bash
   ./scripts/create-resources.sh
   ```

4. **Review created resources**:
   - Check `.env.created` file for all created resource names
   - Copy values to your `.env` file for use in later phases

### Option 2: Manual Setup

#### 1. Create S3 Buckets

Create the following S3 buckets (replace `{unique-id}` with your identifier):

```bash
# Raw data bucket
aws s3 mb s3://sales-raw-data-{unique-id} --region us-east-1

# Clean data bucket
aws s3 mb s3://sales-clean-data-{unique-id} --region us-east-1

# Dashboard bucket (for Nuxt frontend)
aws s3 mb s3://sales-dashboard-{unique-id} --region us-east-1

# Glue scripts bucket
aws s3 mb s3://sales-glue-scripts-{unique-id} --region us-east-1

# Athena results bucket
aws s3 mb s3://sales-athena-results-{unique-id} --region us-east-1
```

**Enable versioning** on all buckets:
```bash
aws s3api put-bucket-versioning \
    --bucket sales-raw-data-{unique-id} \
    --versioning-configuration Status=Enabled
```

**Block public access** (except dashboard bucket):
```bash
aws s3api put-public-access-block \
    --bucket sales-raw-data-{unique-id} \
    --public-access-block-configuration \
    "BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true"
```

#### 2. Configure Dashboard Bucket

Enable static website hosting:
```bash
aws s3 website s3://sales-dashboard-{unique-id} \
    --index-document index.html \
    --error-document index.html
```

Set bucket policy for public read access (needed for CloudFront):
```json
{
    "Version": "2012-10-17",
    "Statement": [
        {
            "Sid": "PublicReadGetObject",
            "Effect": "Allow",
            "Principal": "*",
            "Action": "s3:GetObject",
            "Resource": "arn:aws:s3:::sales-dashboard-{unique-id}/*"
        }
    ]
}
```

```bash
aws s3api put-bucket-policy \
    --bucket sales-dashboard-{unique-id} \
    --policy file://bucket-policy.json
```

Configure CORS:
```json
{
    "CORSRules": [
        {
            "AllowedOrigins": ["*"],
            "AllowedMethods": ["GET", "HEAD"],
            "AllowedHeaders": ["*"],
            "MaxAgeSeconds": 3000
        }
    ]
}
```

#### 3. Create IAM Roles

**Lambda Execution Role**:

Trust policy:
```json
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
```

Permissions needed:
- `AWSLambdaBasicExecutionRole` (managed policy)
- S3 read/write access to raw and clean buckets
- Glue `StartJobRun` permission

**Glue Service Role**:

Trust policy:
```json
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
```

Permissions needed:
- `AWSGlueServiceRole` (managed policy)
- S3 read/write access to all relevant buckets
- Glue catalog permissions

## Verification

After setup, verify resources:

1. **List S3 buckets**:
   ```bash
   aws s3 ls | grep sales
   ```

2. **List IAM roles**:
   ```bash
   aws iam list-roles | grep SalesPipeline
   ```

3. **Check bucket policies**:
   ```bash
   aws s3api get-bucket-policy --bucket sales-dashboard-{unique-id}
   ```

## Cost Considerations

All resources use AWS Free Tier where possible:

- **S3**: First 5GB storage free, 20,000 GET requests/month free
- **Lambda**: 1M free requests/month, 400,000 GB-seconds compute time
- **Glue**: First 10,000 objects cataloged free, $0.44 per DPU-hour
- **Athena**: First 10GB data scanned/month free
- **CloudFront**: First 1TB data transfer out free

**Important**: Monitor your AWS costs regularly, especially Glue job runs and Athena queries.

## Troubleshooting

### Common Issues

1. **Bucket name already exists**:
   - S3 bucket names are globally unique
   - Add a unique identifier (timestamp, username, etc.)

2. **IAM permission errors**:
   - Ensure your AWS user has `iam:CreateRole` and `iam:PutRolePolicy` permissions
   - Check if you're using the correct AWS profile

3. **Region mismatch**:
   - Ensure all resources are created in the same region
   - Check your `.env` file for correct `AWS_REGION`

4. **CORS errors** (later phases):
   - Verify CORS configuration on dashboard bucket
   - Check CloudFront origin settings

## Next Steps

After completing Phase 1:

1. ✅ Verify all resources are created
2. ✅ Save bucket names and role ARNs to `.env` file
3. ➡️ Proceed to **Phase 2: Data Pipeline Backend (ETL)**

## Additional Resources

- [AWS S3 Documentation](https://docs.aws.amazon.com/s3/)
- [AWS IAM Documentation](https://docs.aws.amazon.com/iam/)
- [AWS Free Tier](https://aws.amazon.com/free/)

