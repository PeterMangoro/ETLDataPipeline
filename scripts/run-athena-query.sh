#!/bin/bash

# Run Athena Query
# This script executes a SQL query in Athena and waits for results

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
ATHENA_RESULTS_BUCKET="${S3_ATHENA_RESULTS_BUCKET}"
DATABASE_NAME="${GLUE_DATABASE_NAME:-sales_analytics}"

if [ -z "$ATHENA_RESULTS_BUCKET" ]; then
    echo -e "${RED}Error: S3_ATHENA_RESULTS_BUCKET not found in environment${NC}"
    exit 1
fi

if [ $# -eq 0 ]; then
    echo "Usage: $0 <sql-file>"
    echo "Example: $0 athena/queries/analytics_queries.sql"
    exit 1
fi

SQL_FILE=$1

if [ ! -f "$SQL_FILE" ]; then
    echo -e "${RED}Error: SQL file not found: $SQL_FILE${NC}"
    exit 1
fi

echo -e "${GREEN}========================================${NC}"
echo -e "${GREEN}Running Athena Query${NC}"
echo -e "${GREEN}========================================${NC}"
echo ""
echo "SQL File: $SQL_FILE"
echo "Database: $DATABASE_NAME"
echo "Results Bucket: $ATHENA_RESULTS_BUCKET"
echo ""

# Read SQL file
SQL_QUERY=$(cat "$SQL_FILE")

# Start query execution
echo -e "${YELLOW}Starting query execution...${NC}"
QUERY_ID=$(aws athena start-query-execution \
    --query-string "$SQL_QUERY" \
    --query-execution-context "Database=$DATABASE_NAME" \
    --result-configuration "OutputLocation=s3://$ATHENA_RESULTS_BUCKET/query-results/" \
    --profile "$PROFILE" \
    --region "$REGION" \
    --query 'QueryExecutionId' \
    --output text)

echo "Query Execution ID: $QUERY_ID"
echo ""

# Wait for query to complete
echo -e "${YELLOW}Waiting for query to complete...${NC}"
while true; do
    STATUS=$(aws athena get-query-execution \
        --query-execution-id "$QUERY_ID" \
        --profile "$PROFILE" \
        --region "$REGION" \
        --query 'QueryExecution.Status.State' \
        --output text)
    
    if [ "$STATUS" = "SUCCEEDED" ]; then
        echo -e "${GREEN}✓ Query completed successfully!${NC}"
        break
    elif [ "$STATUS" = "FAILED" ] || [ "$STATUS" = "CANCELLED" ]; then
        echo -e "${RED}✗ Query failed or was cancelled${NC}"
        aws athena get-query-execution \
            --query-execution-id "$QUERY_ID" \
            --profile "$PROFILE" \
            --region "$REGION" \
            --query 'QueryExecution.Status.StateChangeReason' \
            --output text
        exit 1
    else
        echo "  Status: $STATUS (waiting...)"
        sleep 2
    fi
done

# Get results
echo ""
echo -e "${GREEN}Query Results:${NC}"
echo ""

RESULT_LOCATION=$(aws athena get-query-execution \
    --query-execution-id "$QUERY_ID" \
    --profile "$PROFILE" \
    --region "$REGION" \
    --query 'QueryExecution.ResultConfiguration.OutputLocation' \
    --output text)

echo "Results location: $RESULT_LOCATION"
echo ""
echo "To download results:"
echo "  aws s3 cp $RESULT_LOCATION results.csv"

# Optionally download and display results
read -p "Download and display results? (y/n) " -n 1 -r
echo
if [[ $REPLY =~ ^[Yy]$ ]]; then
    aws s3 cp "$RESULT_LOCATION" /tmp/athena-results.csv --profile "$PROFILE" --region "$REGION"
    echo ""
    echo "Results:"
    head -20 /tmp/athena-results.csv
fi

