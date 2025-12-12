import json
import boto3
import csv
import io
import os
from datetime import datetime, timedelta
import random

s3 = boto3.client('s3')

# Sample product catalog
PRODUCTS = [
    {'id': 'P001', 'name': 'Laptop', 'category': 'Electronics', 'base_price': 999.99},
    {'id': 'P002', 'name': 'Mouse', 'category': 'Electronics', 'base_price': 29.99},
    {'id': 'P003', 'name': 'Keyboard', 'category': 'Electronics', 'base_price': 79.99},
    {'id': 'P004', 'name': 'Monitor', 'category': 'Electronics', 'base_price': 299.99},
    {'id': 'P005', 'name': 'Desk Chair', 'category': 'Furniture', 'base_price': 199.99},
    {'id': 'P006', 'name': 'Desk', 'category': 'Furniture', 'base_price': 399.99},
    {'id': 'P007', 'name': 'Notebook', 'category': 'Office Supplies', 'base_price': 9.99},
    {'id': 'P008', 'name': 'Pen Set', 'category': 'Office Supplies', 'base_price': 19.99},
]

REGIONS = ['North', 'South', 'East', 'West', 'Central']
STATUSES = ['completed', 'pending', 'cancelled', 'shipped']

def generate_sales_data(num_records=500):
    """
    Generate realistic e-commerce sales data with intentional data quality issues
    for ETL demonstration purposes.
    
    Args:
        num_records: Number of sales records to generate
        
    Returns:
        CSV string with sales data
    """
    output = io.StringIO()
    writer = csv.writer(output)
    
    # Write CSV header
    writer.writerow([
        'order_id', 'customer_id', 'customer_name', 'product_id', 
        'product_name', 'category', 'quantity', 'unit_price', 
        'total_amount', 'order_date', 'region', 'status', 'discount'
    ])
    
    # Generate records with intentional data quality issues (10% of records)
    for i in range(num_records):
        product = random.choice(PRODUCTS)
        order_date = datetime.now() - timedelta(days=random.randint(0, 90))
        
        quantity = random.randint(1, 5)
        # 30% chance of discount
        discount = round(random.uniform(0, 0.2), 2) if random.random() > 0.7 else 0
        unit_price = product['base_price'] * (1 - discount)
        total_amount = round(unit_price * quantity, 2)
        
        # Introduce data quality issues (10% of records)
        customer_name = f'Customer_{random.randint(1000, 9999)}'
        unit_price_str = unit_price
        
        if random.random() < 0.1:
            if random.random() < 0.5:
                # Missing customer name
                customer_name = ''
            else:
                # Missing unit price
                unit_price_str = ''
        
        # Some records might have invalid dates (5% chance)
        if random.random() < 0.05:
            order_date_str = 'invalid-date'
        else:
            order_date_str = order_date.strftime('%Y-%m-%d')
        
        writer.writerow([
            f'ORD{random.randint(10000, 99999)}',
            f'CUST{random.randint(1000, 9999)}',
            customer_name,
            product['id'],
            product['name'],
            product['category'],
            quantity,
            unit_price_str if unit_price_str else '',
            total_amount,
            order_date_str,
            random.choice(REGIONS),
            random.choice(STATUSES),
            discount
        ])
    
    return output.getvalue()

def lambda_handler(event, context):
    """
    Lambda handler to generate and upload sample sales data to S3.
    
    Event parameters:
    - num_records: Number of records to generate (default: 500)
    """
    bucket_name = os.environ.get('S3_RAW_BUCKET', 'sales-raw-data-themad-1765463319')
    num_records = int(event.get('num_records', 500))
    
    try:
        # Generate CSV data
        csv_data = generate_sales_data(num_records)
        
        # Upload to S3 raw layer with timestamp
        timestamp = datetime.now().strftime('%Y%m%d_%H%M%S')
        key = f'raw/sales/sales_data_{timestamp}.csv'
        
        s3.put_object(
            Bucket=bucket_name,
            Key=key,
            Body=csv_data.encode('utf-8'),
            ContentType='text/csv',
            Metadata={
                'generated_at': datetime.now().isoformat(),
                'num_records': str(num_records),
                'source': 'lambda-data-generator'
            }
        )
        
        file_size = len(csv_data.encode('utf-8'))
        
        print(f"Generated {num_records} sales records")
        print(f"Uploaded to s3://{bucket_name}/{key}")
        print(f"File size: {file_size} bytes")
        
        return {
            'statusCode': 200,
            'body': json.dumps({
                'message': f'Generated {num_records} sales records',
                's3_bucket': bucket_name,
                's3_key': key,
                'file_size_bytes': file_size,
                'timestamp': timestamp
            })
        }
    except Exception as e:
        print(f"Error generating data: {str(e)}")
        return {
            'statusCode': 500,
            'body': json.dumps({
                'error': str(e),
                'message': 'Failed to generate and upload sales data'
            })
        }

