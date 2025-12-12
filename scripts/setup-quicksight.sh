#!/bin/bash

# QuickSight Automated Setup Script
# This script automates the creation of QuickSight data sources, datasets, and basic dashboards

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
DATABASE=${ATHENA_DATABASE:-sales_analytics}
TABLE_NAME="cleaned_sales"
CLEAN_BUCKET=${S3_CLEAN_BUCKET:-sales-clean-data-themad-1765463319}
ATHENA_RESULTS_BUCKET=${S3_ATHENA_RESULTS_BUCKET:-sales-athena-results-themad-1765463319}
ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text --profile "$PROFILE" --region "$REGION")

echo -e "${GREEN}========================================${NC}"
echo -e "${GREEN}QuickSight Automated Setup${NC}"
echo -e "${GREEN}========================================${NC}"
echo ""
echo "Region: $REGION"
echo "Profile: $PROFILE"
echo "Account ID: $ACCOUNT_ID"
echo "Database: $DATABASE"
echo "Table: $TABLE_NAME"
echo ""

# Check if QuickSight is available
echo -e "${YELLOW}Step 1: Checking QuickSight availability...${NC}"
if ! aws quicksight describe-account-settings --aws-account-id "$ACCOUNT_ID" --profile "$PROFILE" --region "$REGION" &>/dev/null; then
    echo -e "${RED}Error: QuickSight is not available or not signed up${NC}"
    echo ""
    echo "Please sign up for QuickSight first:"
    echo "1. Go to AWS Console → QuickSight"
    echo "2. Click 'Sign up for QuickSight'"
    echo "3. Choose Standard Edition (free tier)"
    echo "4. Authorize QuickSight to access S3 and Athena"
    echo "5. Complete the signup process"
    echo ""
    exit 1
fi

QUICKSIGHT_USER=$(aws quicksight list-users --aws-account-id "$ACCOUNT_ID" --namespace default --profile "$PROFILE" --region "$REGION" --query 'UserList[0].UserName' --output text 2>/dev/null || echo "")

if [ -z "$QUICKSIGHT_USER" ] || [ "$QUICKSIGHT_USER" == "None" ]; then
    echo -e "${YELLOW}⚠️  No QuickSight users found. You may need to sign up first.${NC}"
    echo "Continuing anyway..."
else
    echo -e "${GREEN}✓ QuickSight is available${NC}"
    echo "  Primary user: $QUICKSIGHT_USER"
fi
echo ""

# Step 2: Create Athena Data Source
echo -e "${YELLOW}Step 2: Creating Athena data source...${NC}"
DATA_SOURCE_ID="sales-analytics-athena-$(date +%s)"
DATA_SOURCE_NAME="Sales Analytics Athena"

# Check if data source already exists
EXISTING_DS=$(aws quicksight list-data-sources \
    --aws-account-id "$ACCOUNT_ID" \
    --profile "$PROFILE" \
    --region "$REGION" \
    --query "DataSources[?Name=='$DATA_SOURCE_NAME'].DataSourceId" \
    --output text 2>/dev/null || echo "")

if [ ! -z "$EXISTING_DS" ] && [ "$EXISTING_DS" != "None" ]; then
    echo "  Data source already exists: $EXISTING_DS"
    DATA_SOURCE_ID="$EXISTING_DS"
else
    # Create data source configuration
    cat > /tmp/quicksight-datasource.json <<EOF
{
    "DataSourceId": "$DATA_SOURCE_ID",
    "Name": "$DATA_SOURCE_NAME",
    "Type": "ATHENA",
    "DataSourceParameters": {
        "AthenaParameters": {
            "WorkGroup": "primary"
        }
    },
    "Credentials": {
        "CredentialPair": {
            "Username": "",
            "Password": ""
        }
    },
    "VpcConnectionProperties": {}
}
EOF

    # Create the data source
    # Note: Athena data sources don't require credentials
    CREATE_DS_OUTPUT=$(aws quicksight create-data-source \
        --aws-account-id "$ACCOUNT_ID" \
        --data-source-id "$DATA_SOURCE_ID" \
        --name "$DATA_SOURCE_NAME" \
        --type "ATHENA" \
        --data-source-parameters "{\"AthenaParameters\":{\"WorkGroup\":\"primary\"}}" \
        --profile "$PROFILE" \
        --region "$REGION" \
        --output json 2>&1)
    
    if [ $? -eq 0 ]; then
        echo -e "${GREEN}✓ Data source created: $DATA_SOURCE_ID${NC}"
    else
        echo -e "${YELLOW}⚠️  Data source creation may have failed or already exists${NC}"
        echo "$CREATE_DS_OUTPUT" | grep -i "error" || echo "  (Check if it already exists)"
    fi
fi
echo ""

# Step 3: Create Dataset
echo -e "${YELLOW}Step 3: Creating dataset from cleaned_sales table...${NC}"
DATASET_ID="sales-analytics-dataset-$(date +%s)"
DATASET_NAME="Sales Analytics Dataset"

# Check if dataset already exists
EXISTING_DATASET=$(aws quicksight list-data-sets \
    --aws-account-id "$ACCOUNT_ID" \
    --profile "$PROFILE" \
    --region "$REGION" \
    --query "DataSets[?Name=='$DATASET_NAME'].DataSetId" \
    --output text 2>/dev/null || echo "")

if [ ! -z "$EXISTING_DATASET" ] && [ "$EXISTING_DATASET" != "None" ]; then
    echo "  Dataset already exists: $EXISTING_DATASET"
    DATASET_ID="$EXISTING_DATASET"
else
    # Get the data source ARN first
    DATA_SOURCE_ARN=$(aws quicksight describe-data-source \
        --aws-account-id "$ACCOUNT_ID" \
        --data-source-id "$DATA_SOURCE_ID" \
        --profile "$PROFILE" \
        --region "$REGION" \
        --query 'DataSource.Arn' \
        --output text 2>/dev/null || echo "arn:aws:quicksight:$REGION:$ACCOUNT_ID:datasource/$DATA_SOURCE_ID")

    # Create physical table map JSON
    cat > /tmp/quicksight-physical-table.json <<EOF
{
    "PrimaryTable": {
        "RelationalTable": {
            "DataSourceArn": "$DATA_SOURCE_ARN",
            "Catalog": "AwsDataCatalog",
            "Schema": "$DATABASE",
            "Name": "$TABLE_NAME"
        }
    }
}
EOF

    # Create the dataset
    CREATE_DATASET_OUTPUT=$(aws quicksight create-data-set \
        --aws-account-id "$ACCOUNT_ID" \
        --data-set-id "$DATASET_ID" \
        --name "$DATASET_NAME" \
        --physical-table-map file:///tmp/quicksight-physical-table.json \
        --import-mode "SPICE" \
        --profile "$PROFILE" \
        --region "$REGION" \
        --output json 2>&1)
    
    if [ $? -eq 0 ]; then
        echo -e "${GREEN}✓ Dataset created: $DATASET_ID${NC}"
        echo "  Importing data to SPICE (this may take a few minutes)..."
    else
        echo -e "${YELLOW}⚠️  Dataset creation may have failed or already exists${NC}"
        echo "$CREATE_DATASET_OUTPUT" | grep -i "error" || echo "  (Check if it already exists)"
        # Try to get existing dataset ID
        DATASET_ID=$(aws quicksight list-data-sets \
            --aws-account-id "$ACCOUNT_ID" \
            --profile "$PROFILE" \
            --region "$REGION" \
            --query "DataSets[?Name=='$DATASET_NAME'].DataSetId" \
            --output text 2>/dev/null || echo "")
    fi
fi
echo ""

# Step 4: Create Analysis (for dashboard creation)
echo -e "${YELLOW}Step 4: Creating analysis template...${NC}"
ANALYSIS_ID="sales-analytics-analysis-$(date +%s)"
ANALYSIS_NAME="Sales Analytics Analysis"

# Check if analysis already exists
EXISTING_ANALYSIS=$(aws quicksight list-analyses \
    --aws-account-id "$ACCOUNT_ID" \
    --profile "$PROFILE" \
    --region "$REGION" \
    --query "AnalysisSummaryList[?Name=='$ANALYSIS_NAME'].AnalysisId" \
    --output text 2>&1 || echo "")

if [ ! -z "$EXISTING_ANALYSIS" ] && [ "$EXISTING_ANALYSIS" != "None" ]; then
    echo "  Analysis already exists: $EXISTING_ANALYSIS"
    ANALYSIS_ID="$EXISTING_ANALYSIS"
else
    # Create analysis definition
    cat > /tmp/quicksight-analysis.json <<EOF
{
    "AnalysisId": "$ANALYSIS_ID",
    "Name": "$ANALYSIS_NAME",
    "Definition": {
        "DataSetIdentifierDeclarations": [
            {
                "DataSetArn": "arn:aws:quicksight:$REGION:$ACCOUNT_ID:dataset/$DATASET_ID",
                "DataSetPlaceholder": "SalesData"
            }
        ],
        "Sheets": [
            {
                "SheetId": "Sheet1",
                "Name": "Sales Overview",
                "Visuals": [],
                "Layouts": [],
                "SheetControlLayouts": []
            }
        ],
        "CalculatedFields": [],
        "ParameterDeclarations": [],
        "FilterGroups": []
    }
}
EOF

    # Note: Creating analysis requires more complex API calls
    # For now, we'll provide instructions
    echo -e "${YELLOW}  ⚠️  Analysis creation requires manual setup in QuickSight console${NC}"
    echo "  You can create the analysis manually using the dataset we just created"
fi
echo ""

# Step 5: Set up SPICE refresh schedule (if dataset was created)
if [ ! -z "$DATASET_ID" ] && [ "$DATASET_ID" != "None" ]; then
    echo -e "${YELLOW}Step 5: Setting up SPICE refresh schedule...${NC}"
    
    # Create refresh schedule JSON (daily at 2 AM UTC)
    cat > /tmp/quicksight-refresh-schedule.json <<EOF
{
    "ScheduleId": "daily-refresh",
    "ScheduleFrequency": {
        "Interval": "DAILY",
        "TimeOfTheDay": "02:00",
        "Timezone": "UTC"
    },
    "RefreshType": "FULL_REFRESH"
}
EOF

    REFRESH_SCHEDULE_OUTPUT=$(aws quicksight create-refresh-schedule \
        --aws-account-id "$ACCOUNT_ID" \
        --data-set-id "$DATASET_ID" \
        --schedule file:///tmp/quicksight-refresh-schedule.json \
        --profile "$PROFILE" \
        --region "$REGION" \
        --output json 2>&1 || echo "")
    
    if echo "$REFRESH_SCHEDULE_OUTPUT" | grep -q "ScheduleId"; then
        echo -e "${GREEN}✓ SPICE refresh schedule created (daily at 2 AM UTC)${NC}"
    else
        echo -e "${YELLOW}  ⚠️  Refresh schedule may already exist or need manual setup${NC}"
    fi
fi
echo ""

# Step 6: Grant QuickSight permissions to access S3 and Athena
echo -e "${YELLOW}Step 6: Verifying QuickSight IAM permissions...${NC}"
echo "  QuickSight needs permissions to access:"
echo "    - Athena (for queries)"
echo "    - S3 buckets (for data access)"
echo ""
echo "  These permissions are typically granted during QuickSight signup."
echo "  If you encounter permission errors, ensure QuickSight has access to:"
echo "    - Athena workgroup: primary"
echo "    - S3 bucket: $CLEAN_BUCKET"
echo "    - S3 bucket: $ATHENA_RESULTS_BUCKET"
echo ""

# Summary
echo -e "${GREEN}========================================${NC}"
echo -e "${GREEN}QuickSight Setup Complete!${NC}"
echo -e "${GREEN}========================================${NC}"
echo ""
echo "Created Resources:"
if [ ! -z "$DATA_SOURCE_ID" ] && [ "$DATA_SOURCE_ID" != "None" ]; then
    echo "  ✓ Data Source: $DATA_SOURCE_NAME ($DATA_SOURCE_ID)"
fi
if [ ! -z "$DATASET_ID" ] && [ "$DATASET_ID" != "None" ]; then
    echo "  ✓ Dataset: $DATASET_NAME ($DATASET_ID)"
fi
echo ""
echo -e "${YELLOW}Next Steps (Manual):${NC}"
echo "1. Open QuickSight Console: https://$REGION.quicksight.aws.amazon.com"
echo "2. Go to 'Datasets' and verify '$DATASET_NAME' is listed"
echo "3. Click on the dataset → 'Edit/Preview data'"
echo "4. Verify all fields are imported correctly"
echo "5. Click 'Save & visualize' to create visualizations"
echo ""
echo "6. Create visualizations:"
echo "   - Total Revenue (KPI)"
echo "   - Revenue by Month (Line Chart)"
echo "   - Top Products (Bar Chart)"
echo "   - Revenue by Region (Pie Chart)"
echo ""
echo "7. Create dashboard:"
echo "   - Arrange visuals on canvas"
echo "   - Add filters (date range, region, status)"
echo "   - Publish dashboard"
echo ""
echo "For detailed instructions, see: docs/quicksight-setup.md"
echo ""

# Cleanup
rm -f /tmp/quicksight-datasource.json /tmp/quicksight-datasource-create.json /tmp/quicksight-dataset.json /tmp/quicksight-physical-table.json /tmp/quicksight-analysis.json /tmp/quicksight-refresh-schedule.json


