import json
import boto3
import os
import time
import traceback
from datetime import datetime
from typing import Dict, Any
from concurrent.futures import ThreadPoolExecutor, as_completed

athena = boto3.client('athena')
s3 = boto3.client('s3')

# Configuration from environment
DATABASE = os.environ.get('ATHENA_DATABASE', 'sales_analytics')
WORKGROUP = os.environ.get('ATHENA_WORKGROUP', 'primary')
RESULTS_BUCKET = os.environ.get('ATHENA_RESULTS_BUCKET', 'sales-athena-results-themad-1765463319')

# Try without workgroup if workgroup causes issues
USE_WORKGROUP = os.environ.get('USE_WORKGROUP', 'true').lower() == 'true'

def execute_athena_query(query: str) -> Dict[str, Any]:
    """Execute Athena query and return results"""
    try:
        # Start query execution
        # Note: When using a workgroup, don't specify ResultConfiguration in the query
        # The workgroup's ResultConfiguration will be used automatically
        query_params = {
            'QueryString': query,
            'QueryExecutionContext': {'Database': DATABASE}
        }
        
        # Only add WorkGroup if USE_WORKGROUP is true
        # If not using workgroup, specify ResultConfiguration directly
        if USE_WORKGROUP:
            query_params['WorkGroup'] = WORKGROUP
        else:
            query_params['ResultConfiguration'] = {
                'OutputLocation': f's3://{RESULTS_BUCKET}/query-results/'
            }
        
        print(f"Executing query with params: {json.dumps({k: v for k, v in query_params.items() if k != 'QueryString'})}")
        response = athena.start_query_execution(**query_params)
        
        query_execution_id = response['QueryExecutionId']
        
        # Wait for query to complete with adaptive polling
        import time
        max_wait = 60  # 60 seconds timeout
        wait_time = 0
        poll_interval = 0.2  # Start with 200ms for faster response
        
        while wait_time < max_wait:
            status = athena.get_query_execution(QueryExecutionId=query_execution_id)
            state = status['QueryExecution']['Status']['State']
            
            if state == 'SUCCEEDED':
                break
            elif state in ['FAILED', 'CANCELLED']:
                reason = status['QueryExecution']['Status'].get('StateChangeReason', 'Unknown error')
                raise Exception(f"Query {state}: {reason}")
            
            time.sleep(poll_interval)
            wait_time += poll_interval
            # Exponential backoff: increase interval gradually, max 1 second
            poll_interval = min(poll_interval * 1.3, 1.0)
        
        if wait_time >= max_wait:
            raise Exception("Query timeout")
        
        # Get query results
        results = athena.get_query_results(QueryExecutionId=query_execution_id)
        
        # Parse results
        columns = [col['Name'] for col in results['ResultSet']['ResultSetMetadata']['ColumnInfo']]
        rows = []
        
        for row in results['ResultSet']['Rows'][1:]:  # Skip header row
            row_data = {}
            for i, col in enumerate(columns):
                value = row['Data'][i].get('VarCharValue', '')
                # Try to convert to number if possible
                try:
                    if '.' in value:
                        row_data[col] = float(value)
                    else:
                        row_data[col] = int(value)
                except ValueError:
                    row_data[col] = value
            rows.append(row_data)
        
        result = {
            'success': True,
            'data': rows,
            'columns': columns,
            'row_count': len(rows)
        }
        print(f"Query executed successfully: {len(rows)} rows returned")
        return result
        
    except Exception as e:
        import traceback
        error_msg = str(e)
        error_trace = traceback.format_exc()
        print(f"Error executing query: {error_msg}")
        print(f"Traceback: {error_trace}")
        return {
            'success': False,
            'error': error_msg,
            'traceback': error_trace
        }

def get_revenue_by_month() -> Dict[str, Any]:
    """Get monthly revenue data - if only one month, show daily breakdown"""
    # Optimized: Always query daily first, then aggregate if needed
    # This eliminates the extra month_count check query
    query = """
    SELECT 
        year,
        month,
        day,
        COUNT(DISTINCT order_id) as total_orders,
        SUM(net_amount) as total_revenue,
        AVG(net_amount) as avg_order_value
    FROM cleaned_sales
    WHERE status = 'completed'
    GROUP BY year, month, day
    ORDER BY year DESC, month DESC, day DESC
    LIMIT 30;
    """
    
    result = execute_athena_query(query)
    
    # If successful, check if we should aggregate to monthly
    if result.get('success') and result.get('data'):
        data = result['data']
        # Count distinct month combinations
        months = set()
        for row in data:
            months.add(f"{row.get('year', '')}-{row.get('month', '')}")
        
        # If only one month and reasonable number of days, return daily
        if len(months) == 1 and len(data) <= 30:
            print(f"Returning daily breakdown: {len(data)} days in {len(months)} month(s)")
            return result
        elif len(months) > 1:
            # Multiple months - aggregate to monthly
            print(f"Multiple months detected ({len(months)}), aggregating to monthly")
            # Aggregate daily data to monthly
            monthly_data = {}
            for row in data:
                month_key = f"{row.get('year', '')}-{row.get('month', '')}"
                if month_key not in monthly_data:
                    monthly_data[month_key] = {
                        'year': row.get('year'),
                        'month': row.get('month'),
                        'total_orders': 0,
                        'total_revenue': 0.0,
                        'order_values': []
                    }
                monthly_data[month_key]['total_orders'] += row.get('total_orders', 0)
                monthly_data[month_key]['total_revenue'] += row.get('total_revenue', 0)
                monthly_data[month_key]['order_values'].append(row.get('avg_order_value', 0))
            
            # Calculate average order value
            aggregated_rows = []
            for month_key in sorted(monthly_data.keys(), reverse=True):
                data_row = monthly_data[month_key]
                avg_order_value = sum(data_row['order_values']) / len(data_row['order_values']) if data_row['order_values'] else 0
                aggregated_rows.append({
                    'year': data_row['year'],
                    'month': data_row['month'],
                    'total_orders': data_row['total_orders'],
                    'total_revenue': data_row['total_revenue'],
                    'avg_order_value': avg_order_value
                })
            
            return {
                'success': True,
                'data': aggregated_rows,
                'columns': ['year', 'month', 'total_orders', 'total_revenue', 'avg_order_value'],
                'row_count': len(aggregated_rows)
            }
    
    # Return result as-is (daily)
    return result

def get_top_products(limit: int = 10) -> Dict[str, Any]:
    """Get top products by revenue"""
    query = f"""
    SELECT 
        product_name,
        category,
        SUM(net_amount) as total_revenue,
        SUM(quantity) as total_quantity
    FROM cleaned_sales
    WHERE status = 'completed'
    GROUP BY product_name, category
    ORDER BY total_revenue DESC
    LIMIT {limit};
    """
    return execute_athena_query(query)

def get_revenue_by_region() -> Dict[str, Any]:
    """Get revenue by region"""
    query = """
    SELECT 
        region,
        SUM(net_amount) as total_revenue,
        COUNT(DISTINCT order_id) as order_count
    FROM cleaned_sales
    WHERE status = 'completed'
    GROUP BY region
    ORDER BY total_revenue DESC;
    """
    return execute_athena_query(query)

def get_category_performance() -> Dict[str, Any]:
    """Get category performance"""
    query = """
    SELECT 
        category,
        SUM(net_amount) as total_revenue,
        COUNT(DISTINCT product_id) as product_count
    FROM cleaned_sales
    WHERE status = 'completed'
    GROUP BY category
    ORDER BY total_revenue DESC;
    """
    return execute_athena_query(query)

def get_summary_stats() -> Dict[str, Any]:
    """Get summary statistics"""
    query = """
    SELECT 
        COUNT(DISTINCT order_id) as total_orders,
        COUNT(DISTINCT customer_id) as total_customers,
        SUM(net_amount) as total_revenue,
        AVG(net_amount) as avg_order_value,
        COUNT(DISTINCT product_id) as active_products
    FROM cleaned_sales
    WHERE status = 'completed';
    """
    return execute_athena_query(query)

def transform_for_frontend(query_result: Dict[str, Any], chart_type: str) -> Dict[str, Any]:
    """Transform Athena results to frontend format"""
    if not query_result.get('success') or not query_result.get('data'):
        return {
            'labels': [],
            'values': []
        }
    
    data = query_result['data']
    
    if chart_type == 'revenue':
        # Monthly or daily revenue: labels = date, values = revenue
        # Check if we have 'day' field (daily data) or just month (monthly data)
        if data and len(data) > 0 and 'day' in data[0]:
            # Daily data: format as "MM-DD"
            labels = [f"{str(row.get('month', '')).zfill(2)}-{str(row.get('day', '')).zfill(2)}" for row in data]
        else:
            # Monthly data: format as "YYYY-MM"
            labels = [f"{row.get('year', '')}-{str(row.get('month', '')).zfill(2)}" for row in data]
        values = [float(row.get('total_revenue', 0)) for row in data]
        return {'labels': labels, 'values': values}
    
    elif chart_type == 'products':
        # Top products: labels = product names, values = revenue
        labels = [row.get('product_name', '') for row in data]
        values = [float(row.get('total_revenue', 0)) for row in data]
        return {'labels': labels, 'values': values}
    
    elif chart_type == 'regions':
        # Regions: labels = region names, values = revenue
        labels = [row.get('region', '') for row in data]
        values = [float(row.get('total_revenue', 0)) for row in data]
        return {'labels': labels, 'values': values}
    
    elif chart_type == 'categories':
        # Categories: labels = category names, values = revenue
        labels = [row.get('category', '') for row in data]
        values = [float(row.get('total_revenue', 0)) for row in data]
        return {'labels': labels, 'values': values}
    
    return {'labels': [], 'values': []}

def lambda_handler(event, context):
    """API Gateway Lambda handler"""
    handler_start_time = time.time()
    
    # CORS headers for all responses
    cors_headers = {
        'Access-Control-Allow-Origin': '*',
        'Access-Control-Allow-Headers': 'Content-Type,X-Amz-Date,Authorization,X-Api-Key,X-Amz-Security-Token',
        'Access-Control-Allow-Methods': 'GET,OPTIONS'
    }
    
    # Default error response
    default_error_response = {
        'statusCode': 500,
        'headers': cors_headers,
        'body': json.dumps({
            'error': 'Internal server error',
            'stats': {'totalRevenue': 0.0, 'totalOrders': 0, 'avgOrderValue': 0.0, 'activeProducts': 0},
            'charts': {
                'revenue': {'labels': [], 'values': []},
                'products': {'labels': [], 'values': []},
                'regions': {'labels': [], 'values': []},
                'categories': {'labels': [], 'values': []}
            }
        })
    }
    
    try:
        # Log the event for debugging (truncated for large events)
        event_str = json.dumps(event)
        if len(event_str) > 1000:
            print(f"Event received (truncated): {event_str[:1000]}...")
        else:
            print(f"Event received: {event_str}")
        
        if context:
            print(f"Context: {context.function_name}")
            print(f"Remaining time: {context.get_remaining_time_in_millis()} ms")
        
        # Handle CORS preflight
        http_method = event.get('httpMethod', '')
        if not http_method:
            # Try API Gateway v2 format
            http_method = event.get('requestContext', {}).get('http', {}).get('method', '')
        
        if http_method == 'OPTIONS':
            return {
                'statusCode': 200,
                'headers': cors_headers,
                'body': ''
            }
        
        # Get path - handle both API Gateway formats
        path = event.get('path', '')
        if not path:
            # Try alternative path formats
            path = event.get('rawPath', '')
            if not path:
                path = event.get('requestContext', {}).get('path', '')
                if not path:
                    # Try resource path
                    path = event.get('requestContext', {}).get('resourcePath', '')
        
        query_params = event.get('queryStringParameters') or {}
        
        print(f"Processing request: method={http_method}, path={path}")
        
        # Route to appropriate handler - accept any path ending in /analytics
        if '/analytics' in path or path == '/analytics' or path == '/analytics/':
            print("Fetching analytics data from Athena...")
            start_time = time.time()
            
            try:
                # Run all queries in parallel for better performance
                print("  - Starting parallel query execution...")
                with ThreadPoolExecutor(max_workers=5) as executor:
                    # Submit all queries
                    future_to_query = {
                        executor.submit(get_revenue_by_month): 'revenue',
                        executor.submit(get_top_products): 'products',
                        executor.submit(get_revenue_by_region): 'regions',
                        executor.submit(get_category_performance): 'categories',
                        executor.submit(get_summary_stats): 'stats'
                    }
                    
                    # Collect results as they complete
                    results = {}
                    for future in as_completed(future_to_query):
                        query_name = future_to_query[future]
                        try:
                            result = future.result()
                            results[query_name] = result
                            print(f"  - {query_name.capitalize()} query completed: {result.get('success', False)}")
                        except Exception as e:
                            print(f"  - {query_name.capitalize()} query failed: {e}")
                            results[query_name] = {'success': False, 'data': [], 'error': str(e)}
                
                query_time = time.time() - start_time
                print(f"  - All queries completed in {query_time:.2f} seconds")
                
                # Extract results
                revenue_result = results.get('revenue', {'success': False, 'data': []})
                products_result = results.get('products', {'success': False, 'data': []})
                regions_result = results.get('regions', {'success': False, 'data': []})
                categories_result = results.get('categories', {'success': False, 'data': []})
                stats_result = results.get('stats', {'success': False, 'data': []})
                
                # Transform data for frontend - handle errors gracefully
                try:
                    stats_data = stats_result.get('data', [{}])[0] if stats_result.get('data') else {}
                except Exception as e:
                    print(f"Error extracting stats data: {e}")
                    stats_data = {}
                
                print(f"Stats data: {stats_data}")
                
                # Build response data with safe defaults
                try:
                    response_data = {
                        'stats': {
                            'totalRevenue': float(stats_data.get('total_revenue', 0)) if stats_data else 0.0,
                            'totalOrders': int(stats_data.get('total_orders', 0)) if stats_data else 0,
                            'avgOrderValue': float(stats_data.get('avg_order_value', 0)) if stats_data else 0.0,
                            'activeProducts': int(stats_data.get('active_products', 0)) if stats_data else 0
                        },
                        'charts': {
                            'revenue': transform_for_frontend(revenue_result, 'revenue'),
                            'products': transform_for_frontend(products_result, 'products'),
                            'regions': transform_for_frontend(regions_result, 'regions'),
                            'categories': transform_for_frontend(categories_result, 'categories')
                        }
                    }
                except Exception as e:
                    print(f"Error building response data: {e}")
                    # Return empty data structure
                    response_data = {
                        'stats': {
                            'totalRevenue': 0.0,
                            'totalOrders': 0,
                            'avgOrderValue': 0.0,
                            'activeProducts': 0
                        },
                        'charts': {
                            'revenue': {'labels': [], 'values': []},
                            'products': {'labels': [], 'values': []},
                            'regions': {'labels': [], 'values': []},
                            'categories': {'labels': [], 'values': []}
                        }
                    }
                
                print(f"Response data prepared successfully")
                
                # Serialize response body safely
                try:
                    response_body = json.dumps(response_data)
                    print(f"Response body serialized, length: {len(response_body)} bytes")
                except Exception as e:
                    print(f"Error serializing response: {e}")
                    import traceback
                    print(f"Traceback: {traceback.format_exc()}")
                    response_body = json.dumps({
                        'stats': {'totalRevenue': 0.0, 'totalOrders': 0, 'avgOrderValue': 0.0, 'activeProducts': 0},
                        'charts': {'revenue': {'labels': [], 'values': []}, 'products': {'labels': [], 'values': []}, 'regions': {'labels': [], 'values': []}, 'categories': {'labels': [], 'values': []}}
                    })
                
                handler_time = time.time() - handler_start_time
                print(f"Total handler execution time: {handler_time:.2f} seconds")
                
                response = {
                    'statusCode': 200,
                    'headers': {
                        **cors_headers,
                        'Content-Type': 'application/json'
                    },
                    'body': response_body
                }
                
                print(f"Returning response with statusCode: {response['statusCode']}")
                print(f"Response headers: {list(response['headers'].keys())}")
                return response
            except Exception as inner_e:
                import traceback
                print(f"Error in analytics handler: {inner_e}")
                print(f"Traceback: {traceback.format_exc()}")
                # Return error response with CORS headers
                return {
                    'statusCode': 500,
                    'headers': {
                        **cors_headers,
                        'Content-Type': 'application/json'
                    },
                    'body': json.dumps({
                        'error': str(inner_e),
                        'message': 'Error fetching analytics data',
                        'stats': {'totalRevenue': 0.0, 'totalOrders': 0, 'avgOrderValue': 0.0, 'activeProducts': 0},
                        'charts': {'revenue': {'labels': [], 'values': []}, 'products': {'labels': [], 'values': []}, 'regions': {'labels': [], 'values': []}, 'categories': {'labels': [], 'values': []}}
                    })
                }
        
        else:
            return {
                'statusCode': 404,
                'headers': {
                    **cors_headers,
                    'Content-Type': 'application/json'
                },
                'body': json.dumps({'error': 'Not found'})
            }
            
    except Exception as e:
        import traceback
        error_msg = str(e)
        error_trace = traceback.format_exc()
        print(f"Error: {error_msg}")
        print(f"Traceback: {error_trace}")
        return {
            'statusCode': 500,
            'headers': {
                **cors_headers,
                'Content-Type': 'application/json'
            },
            'body': json.dumps({
                'error': error_msg,
                'message': 'Internal server error',
                'traceback': error_trace if os.environ.get('DEBUG', 'false') == 'true' else None
            })
        }

