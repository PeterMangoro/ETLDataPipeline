import sys
from awsglue.transforms import *
from awsglue.utils import getResolvedOptions
from pyspark.context import SparkContext
from awsglue.context import GlueContext
from awsglue.job import Job
from awsglue.dynamicframe import DynamicFrame
from pyspark.sql.functions import (
    col, when, to_date, year, month, dayofmonth,
    trim, upper, lower, regexp_replace, coalesce,
    round as spark_round
)
from pyspark.sql.types import DecimalType, StringType

## @params: ['JOB_NAME', 's3_raw_path', 's3_clean_path']
args = getResolvedOptions(sys.argv, ['JOB_NAME', 's3_raw_path', 's3_clean_path'])

sc = SparkContext()
glueContext = GlueContext(sc)
spark = glueContext.spark_session
job = Job(glueContext)
job.init(args['JOB_NAME'], args)

print("=" * 60)
print(f"Starting ETL Job: {args['JOB_NAME']}")
print(f"Reading from: {args['s3_raw_path']}")
print(f"Writing to: {args['s3_clean_path']}")
print("=" * 60)

# Step 1: Read raw CSV data from S3
print("\nStep 1: Reading raw data from S3...")
try:
    raw_data = glueContext.create_dynamic_frame.from_options(
        connection_type="s3",
        connection_options={"paths": [args['s3_raw_path']]},
        format="csv",
        format_options={
            "withHeader": True,
            "separator": ","
        }
    )
    
    # Convert to DataFrame for easier manipulation
    df = raw_data.toDF()
    initial_count = df.count()
    print(f"✓ Successfully read {initial_count} raw records")
except Exception as e:
    print(f"✗ Error reading raw data: {str(e)}")
    raise

# Step 2: Data Cleaning
print("\nStep 2: Cleaning data...")

# Remove rows with missing critical fields
df_cleaned = df.filter(
    col("order_id").isNotNull() &
    col("product_id").isNotNull() &
    col("order_date").isNotNull()
)
print(f"  - Filtered out records with missing critical fields")
print(f"  - Records after filtering: {df_cleaned.count()}")

# Clean and standardize text fields
df_cleaned = df_cleaned.withColumn(
    "customer_name",
    when(
        (col("customer_name").isNull()) | (trim(col("customer_name")) == ""),
        "Unknown"
    ).otherwise(trim(col("customer_name")))
).withColumn(
    "region",
    upper(trim(col("region")))
).withColumn(
    "status",
    lower(trim(col("status")))
).withColumn(
    "category",
    trim(col("category"))
).withColumn(
    "product_name",
    trim(col("product_name"))
)

print("  - Standardized text fields (trimmed, case-normalized)")

# Handle missing prices - calculate from total_amount / quantity if available
df_cleaned = df_cleaned.withColumn(
    "unit_price",
    when(
        (col("unit_price").isNull()) | (col("unit_price") == "") | (col("unit_price") == "0"),
        col("total_amount") / col("quantity")
    ).otherwise(col("unit_price"))
).withColumn(
    "unit_price",
    col("unit_price").cast(DecimalType(10, 2))
).withColumn(
    "total_amount",
    when(
        (col("total_amount").isNull()) | (col("total_amount") == ""),
        col("unit_price") * col("quantity")
    ).otherwise(col("total_amount"))
).withColumn(
    "total_amount",
    col("total_amount").cast(DecimalType(10, 2))
)

print("  - Fixed missing prices and amounts")

# Step 3: Data Transformation
print("\nStep 3: Transforming data...")

# Parse and validate dates
df_cleaned = df_cleaned.withColumn(
    "order_date_parsed",
    to_date(col("order_date"), "yyyy-MM-dd")
).filter(
    col("order_date_parsed").isNotNull()  # Remove invalid dates
)

valid_date_count = df_cleaned.count()
print(f"  - Filtered out records with invalid dates")
print(f"  - Records with valid dates: {valid_date_count}")

# Extract date components for partitioning
df_cleaned = df_cleaned.withColumn(
    "year",
    year(col("order_date_parsed"))
).withColumn(
    "month",
    month(col("order_date_parsed"))
).withColumn(
    "day",
    dayofmonth(col("order_date_parsed"))
)

print("  - Extracted date components (year, month, day)")

# Calculate derived fields
df_cleaned = df_cleaned.withColumn(
    "discount_amount",
    spark_round(col("total_amount") * col("discount"), 2)
).withColumn(
    "net_amount",
    spark_round(col("total_amount") - col("discount_amount"), 2)
)

print("  - Calculated discount_amount and net_amount")

# Ensure quantity is integer
df_cleaned = df_cleaned.withColumn(
    "quantity",
    col("quantity").cast("int")
)

# Select final columns in proper order
final_df = df_cleaned.select(
    col("order_id"),
    col("customer_id"),
    col("customer_name"),
    col("product_id"),
    col("product_name"),
    col("category"),
    col("quantity"),
    col("unit_price"),
    col("total_amount"),
    col("discount"),
    col("discount_amount"),
    col("net_amount"),
    col("order_date_parsed").alias("order_date"),
    col("region"),
    col("status"),
    col("year"),
    col("month"),
    col("day")
)

final_count = final_df.count()
print(f"\n✓ Final cleaned records: {final_count}")
print(f"  Records removed: {initial_count - final_count}")

# Step 4: Write to S3 in Parquet format (partitioned by date)
print("\nStep 4: Writing cleaned data to S3...")
try:
    cleaned_dynamic_frame = DynamicFrame.fromDF(final_df, glueContext, "cleaned_sales_data")
    
    glueContext.write_dynamic_frame.from_options(
        frame=cleaned_dynamic_frame,
        connection_type="s3",
        connection_options={
            "path": args['s3_clean_path'],
            "partitionKeys": ["year", "month", "day"]
        },
        format="parquet",
        format_options={"compression": "snappy"}
    )
    
    print(f"✓ Successfully wrote cleaned data to {args['s3_clean_path']}")
    print(f"  Format: Parquet (Snappy compression)")
    print(f"  Partitioned by: year/month/day")
except Exception as e:
    print(f"✗ Error writing cleaned data: {str(e)}")
    raise

print("\n" + "=" * 60)
print("ETL Job Completed Successfully!")
print(f"Processed {final_count} records")
print("=" * 60)

job.commit()

