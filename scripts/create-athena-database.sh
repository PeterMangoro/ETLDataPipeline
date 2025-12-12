#!/bin/bash

# Create Glue Data Catalog Database for Athena
# This script creates the database that Athena will use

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
DATABASE_NAME="${GLUE_DATABASE_NAME:-sales_analytics}"

echo -e "${GREEN}========================================${NC}"
echo -e "${GREEN}Creating Glue Data Catalog Database${NC}"
echo -e "${GREEN}========================================${NC}"
echo ""

# Check if database already exists
if aws glue get-database --name "$DATABASE_NAME" --profile "$PROFILE" --region "$REGION" > /dev/null 2>&1; then
    echo -e "${YELLOW}Database '$DATABASE_NAME' already exists${NC}"
    echo "Skipping creation..."
else
    echo -e "${YELLOW}Creating database: $DATABASE_NAME${NC}"
    
    aws glue create-database \
        --database-input "{
            \"Name\": \"$DATABASE_NAME\",
            \"Description\": \"Sales Analytics Database for E-Commerce Data Pipeline\",
            \"LocationUri\": \"s3://${S3_CLEAN_BUCKET}/clean/sales/\"
        }" \
        --profile "$PROFILE" \
        --region "$REGION"
    
    echo -e "${GREEN}  ✓ Database created: $DATABASE_NAME${NC}"
fi

# List databases
echo ""
echo -e "${GREEN}Available databases:${NC}"
aws glue get-databases \
    --profile "$PROFILE" \
    --region "$REGION" \
    --query "DatabaseList[?contains(Name, 'sales')].{Name:Name, Location:LocationUri}" \
    --output table

echo ""
echo -e "${GREEN}========================================${NC}"
echo -e "${GREEN}Database Setup Complete!${NC}"
echo -e "${GREEN}========================================${NC}"
echo ""
echo -e "${YELLOW}Next Steps:${NC}"
echo "  1. Run the CREATE TABLE query in Athena Query Editor"
echo "  2. Or use: aws athena start-query-execution with the SQL from athena/queries/create_tables.sql"
echo "  3. Test queries from athena/queries/analytics_queries.sql"

