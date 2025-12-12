import json
import boto3
import os
from datetime import datetime

glue = boto3.client('glue')
s3 = boto3.client('s3')

def lambda_handler(event, context):
    """
    Lambda function triggered by S3 event when a new CSV file is uploaded.
    Starts the AWS Glue ETL job to process the data.
    
    Event structure (from S3):
    {
        "Records": [{
            "s3": {
                "bucket": {"name": "bucket-name"},
                "object": {"key": "path/to/file.csv"}
            }
        }]
    }
    """
    try:
        # Extract S3 event details
        bucket = event['Records'][0]['s3']['bucket']['name']
        key = event['Records'][0]['s3']['object']['key']
        
        # Decode URL-encoded key (S3 keys are URL-encoded in events)
        import urllib.parse
        key = urllib.parse.unquote_plus(key)
        
        print(f"New file uploaded: s3://{bucket}/{key}")
        
        # Configuration from environment variables
        glue_job_name = os.environ.get('GLUE_JOB_NAME', 'sales-etl-job')
        clean_bucket = os.environ.get('S3_CLEAN_BUCKET', bucket.replace('raw', 'clean'))
        
        # Generate partition path based on current date
        current_date = datetime.now()
        clean_path = (
            f's3://{clean_bucket}/clean/sales/'
            f'year={current_date.year}/'
            f'month={current_date.month:02d}/'
            f'day={current_date.day:02d}/'
        )
        
        # Start Glue ETL job with parameters
        print(f"Starting Glue job: {glue_job_name}")
        print(f"Source: s3://{bucket}/{key}")
        print(f"Destination: {clean_path}")
        
        response = glue.start_job_run(
            JobName=glue_job_name,
            Arguments={
                '--s3_raw_path': f's3://{bucket}/{key}',
                '--s3_clean_path': clean_path,
                '--job-bookmark-option': 'job-bookmark-enable',
                '--enable-metrics': 'true',
                '--enable-continuous-cloudwatch-log': 'true'
            }
        )
        
        job_run_id = response['JobRunId']
        print(f"Glue job started successfully: {job_run_id}")
        
        return {
            'statusCode': 200,
            'body': json.dumps({
                'message': 'ETL job triggered successfully',
                'jobRunId': job_run_id,
                'sourceFile': f's3://{bucket}/{key}',
                'destinationPath': clean_path,
                'glueJobName': glue_job_name
            })
        }
    except KeyError as e:
        error_msg = f"Invalid event structure: missing key {str(e)}"
        print(f"Error: {error_msg}")
        return {
            'statusCode': 400,
            'body': json.dumps({
                'error': error_msg,
                'message': 'Invalid S3 event structure'
            })
        }
    except Exception as e:
        error_msg = f"Failed to start Glue job: {str(e)}"
        print(f"Error: {error_msg}")
        return {
            'statusCode': 500,
            'body': json.dumps({
                'error': error_msg,
                'message': 'Failed to trigger ETL job'
            })
        }

