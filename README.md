# AWS Data Pipeline & Analytics System

E-Commerce Sales Analytics Pipeline using AWS services for data processing, storage, and visualization.

## Project Overview

This project implements a complete ETL data pipeline that:
- Ingests raw CSV sales data
- Cleans and transforms data using AWS Glue
- Stores cleaned data in Parquet format
- Enables SQL queries via Amazon Athena
- Visualizes data through QuickSight and a Nuxt 4 dashboard
- Serves the dashboard via CloudFront with HTTPS

## Architecture

```
Data Flow:
CSV Upload → S3 Raw → Lambda Trigger → Glue ETL → S3 Clean (Parquet) → Athena → QuickSight/Nuxt Dashboard
                                                                    ↓
                                                              CloudFront (HTTPS)
```

## AWS Services Used

- **S3**: Raw and clean data storage, static website hosting
- **Lambda**: Trigger ETL jobs, generate test data
- **AWS Glue**: ETL processing and data transformation
- **Amazon Athena**: SQL queries on cleaned data
- **CloudFront**: CDN with HTTPS for dashboard access
- **QuickSight**: Data visualization dashboards

## Project Structure

```
cloudComputing2/
├── README.md
├── .env.example                    # Environment variables template
├── scripts/
│   └── create-resources.sh        # Phase 1: Infrastructure setup
├── setup/
│   ├── aws-setup-guide.md         # Detailed setup instructions
│   ├── iam-policies/              # IAM policy templates
│   └── s3-bucket-policies/        # S3 bucket policy templates
├── lambda/                         # Lambda functions (Phase 2)
├── glue/                          # Glue ETL scripts (Phase 2)
├── athena/                        # Athena queries (Phase 3)
├── frontend/                      # Nuxt 4 dashboard (Phase 4)
└── docs/                          # Documentation (Phase 6)
```

## Live Dashboard

🌐 **Access the dashboard**: [https://d24qvmyb9bbs17.cloudfront.net](https://d24qvmyb9bbs17.cloudfront.net)

*Note: CloudFront distribution is currently deploying (15-20 minutes). Dashboard will be accessible once deployment completes.*

**API Endpoint**: https://t31qg9w7w2.execute-api.us-east-1.amazonaws.com/prod/analytics

## Getting Started

### Prerequisites

1. AWS Account with appropriate permissions
2. AWS CLI installed and configured
3. Node.js and npm (for frontend development)

### Phase 1: Infrastructure Setup

1. **Copy environment template**:
   ```bash
   cp .env.example .env
   ```

2. **Edit `.env` file** with your AWS configuration:
   ```bash
   AWS_REGION=us-east-1
   AWS_PROFILE=default
   ```

3. **Run the setup script**:
   ```bash
   ./scripts/create-resources.sh
   ```

4. **Review created resources**:
   - Check `.env.created` file for resource names
   - Copy values to your `.env` file

For detailed manual setup instructions, see [setup/aws-setup-guide.md](setup/aws-setup-guide.md)

## Implementation Phases

- **Phase 1**: Core AWS Infrastructure Setup ✅
- **Phase 2**: Data Pipeline Backend (ETL) ✅
- **Phase 3**: Analytics & Query Layer (Athena) ✅
- **Phase 4**: Frontend Development (Nuxt 4) ✅
- **Phase 5**: CloudFront & Deployment ✅
- **Phase 6**: QuickSight Integration & Documentation ✅
- **Phase 7**: API Gateway + Lambda for Real-Time Analytics ✅
- **Phase 8**: QuickSight Automation Script ✅

**Status**: All phases complete! 🎉

### Phase 7: API Gateway + Lambda

The dashboard now connects to real Athena data via API Gateway:

1. **Deploy Analytics API Lambda**:
   ```bash
   bash scripts/deploy-analytics-api.sh
   ```

2. **Setup API Gateway**:
   ```bash
   bash scripts/setup-api-gateway.sh
   ```

3. **Frontend automatically uses API** when configured in `nuxt.config.ts`

See [docs/api-setup.md](docs/api-setup.md) for detailed API setup instructions.

### Phase 8: QuickSight Automation

Automated script to set up QuickSight data sources and datasets:

1. **Run QuickSight setup script**:
   ```bash
   bash scripts/setup-quicksight.sh
   ```

2. **The script will**:
   - Check QuickSight availability
   - Create Athena data source connection
   - Create dataset from `cleaned_sales` table
   - Set up SPICE refresh schedule (daily at 2 AM UTC)
   - Provide next steps for manual visualization creation

3. **Complete setup manually**:
   - Open QuickSight Console
   - Create visualizations (KPIs, charts, graphs)
   - Build and publish dashboard

See [docs/quicksight-setup.md](docs/quicksight-setup.md) for detailed QuickSight setup instructions.

## Cost Considerations

All resources use AWS Free Tier where possible:
- S3: First 5GB storage free
- Lambda: 1M free requests/month
- Glue: First 10,000 objects cataloged free
- Athena: First 10GB data scanned/month free
- CloudFront: First 1TB data transfer out free
- API Gateway: First 1M API calls/month free

**Important**: Monitor AWS costs regularly, especially Glue job runs and Athena queries.

## Documentation

- [Setup Guide](setup/aws-setup-guide.md) - Detailed infrastructure setup
- [Architecture Documentation](docs/architecture.md) - System architecture
- [AWS Services Integration](docs/aws-services-integration.md) - Complete list of AWS services and how they work together
- [API Setup Guide](docs/api-setup.md) - API Gateway + Lambda setup
- [QuickSight Setup](docs/quicksight-setup.md) - QuickSight dashboard setup

## License

This project is for educational purposes as part of a cloud computing course.

## Author

Cloud Computing Class Project - December 2025

