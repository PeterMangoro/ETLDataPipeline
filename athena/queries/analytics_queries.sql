-- Phase 3: Analytics Queries for Sales Data
-- These queries demonstrate various analytics use cases on the cleaned sales data

USE sales_analytics;

-- ============================================================================
-- 1. TOTAL REVENUE BY MONTH
-- ============================================================================
-- Shows monthly revenue trends, order counts, and average order values
SELECT 
    year,
    month,
    COUNT(DISTINCT order_id) as total_orders,
    SUM(net_amount) as total_revenue,
    AVG(net_amount) as avg_order_value,
    SUM(quantity) as total_items_sold,
    COUNT(DISTINCT customer_id) as unique_customers
FROM cleaned_sales
WHERE status = 'completed'
GROUP BY year, month
ORDER BY year DESC, month DESC;

-- ============================================================================
-- 2. TOP 10 PRODUCTS BY REVENUE
-- ============================================================================
-- Identifies best-selling products by revenue
SELECT 
    product_id,
    product_name,
    category,
    SUM(quantity) as total_quantity_sold,
    SUM(net_amount) as total_revenue,
    AVG(unit_price) as avg_price,
    COUNT(DISTINCT order_id) as order_count
FROM cleaned_sales
WHERE status = 'completed'
GROUP BY product_id, product_name, category
ORDER BY total_revenue DESC
LIMIT 10;

-- ============================================================================
-- 3. REVENUE BY REGION
-- ============================================================================
-- Regional sales performance analysis
SELECT 
    region,
    COUNT(DISTINCT order_id) as order_count,
    COUNT(DISTINCT customer_id) as customer_count,
    SUM(net_amount) as total_revenue,
    AVG(net_amount) as avg_order_value,
    SUM(quantity) as total_items_sold,
    ROUND(SUM(net_amount) * 100.0 / SUM(SUM(net_amount)) OVER (), 2) as revenue_percentage
FROM cleaned_sales
WHERE status = 'completed'
GROUP BY region
ORDER BY total_revenue DESC;

-- ============================================================================
-- 4. DAILY SALES TREND (LAST 30 DAYS)
-- ============================================================================
-- Daily sales performance for recent period
SELECT 
    order_date,
    COUNT(DISTINCT order_id) as daily_orders,
    SUM(net_amount) as daily_revenue,
    SUM(quantity) as total_items_sold,
    COUNT(DISTINCT customer_id) as daily_customers,
    AVG(net_amount) as avg_order_value
FROM cleaned_sales
WHERE status = 'completed'
    AND order_date >= CURRENT_DATE - INTERVAL '30' DAY
GROUP BY order_date
ORDER BY order_date DESC;

-- ============================================================================
-- 5. CATEGORY PERFORMANCE
-- ============================================================================
-- Sales performance by product category
SELECT 
    category,
    COUNT(DISTINCT product_id) as product_count,
    COUNT(DISTINCT order_id) as order_count,
    SUM(quantity) as total_quantity,
    SUM(net_amount) as total_revenue,
    AVG(unit_price) as avg_product_price,
    AVG(net_amount) as avg_order_value,
    ROUND(SUM(net_amount) * 100.0 / SUM(SUM(net_amount)) OVER (), 2) as revenue_percentage
FROM cleaned_sales
WHERE status = 'completed'
GROUP BY category
ORDER BY total_revenue DESC;

-- ============================================================================
-- 6. ORDER STATUS DISTRIBUTION
-- ============================================================================
-- Overview of order statuses
SELECT 
    status,
    COUNT(*) as order_count,
    COUNT(DISTINCT order_id) as unique_orders,
    ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER (), 2) as percentage,
    SUM(CASE WHEN status = 'completed' THEN net_amount ELSE 0 END) as completed_revenue
FROM cleaned_sales
GROUP BY status
ORDER BY order_count DESC;

-- ============================================================================
-- 7. CUSTOMER ANALYSIS - TOP CUSTOMERS BY REVENUE
-- ============================================================================
-- Identifies highest value customers
SELECT 
    customer_id,
    customer_name,
    COUNT(DISTINCT order_id) as order_count,
    SUM(net_amount) as total_revenue,
    AVG(net_amount) as avg_order_value,
    SUM(quantity) as total_items_purchased,
    MIN(order_date) as first_order_date,
    MAX(order_date) as last_order_date
FROM cleaned_sales
WHERE status = 'completed'
GROUP BY customer_id, customer_name
ORDER BY total_revenue DESC
LIMIT 20;

-- ============================================================================
-- 8. MONTHLY GROWTH ANALYSIS
-- ============================================================================
-- Month-over-month growth comparison
WITH monthly_revenue AS (
    SELECT 
        year,
        month,
        SUM(net_amount) as revenue
    FROM cleaned_sales
    WHERE status = 'completed'
    GROUP BY year, month
),
monthly_with_prev AS (
    SELECT 
        year,
        month,
        revenue,
        LAG(revenue) OVER (ORDER BY year, month) as prev_month_revenue
    FROM monthly_revenue
)
SELECT 
    year,
    month,
    revenue as current_month_revenue,
    prev_month_revenue,
    revenue - prev_month_revenue as revenue_change,
    ROUND((revenue - prev_month_revenue) * 100.0 / NULLIF(prev_month_revenue, 0), 2) as growth_percentage
FROM monthly_with_prev
ORDER BY year DESC, month DESC;

-- ============================================================================
-- 9. PRODUCT PERFORMANCE BY REGION
-- ============================================================================
-- Shows which products sell best in which regions
SELECT 
    region,
    product_name,
    category,
    SUM(quantity) as total_quantity,
    SUM(net_amount) as total_revenue,
    COUNT(DISTINCT order_id) as order_count
FROM cleaned_sales
WHERE status = 'completed'
GROUP BY region, product_name, category
ORDER BY region, total_revenue DESC;

-- ============================================================================
-- 10. DISCOUNT ANALYSIS
-- ============================================================================
-- Analyzes discount usage and impact
SELECT 
    CASE 
        WHEN discount = 0 THEN 'No Discount'
        WHEN discount < 0.1 THEN 'Low Discount (<10%)'
        WHEN discount < 0.2 THEN 'Medium Discount (10-20%)'
        ELSE 'High Discount (>20%)'
    END as discount_category,
    COUNT(*) as order_count,
    SUM(net_amount) as total_revenue,
    SUM(discount_amount) as total_discounts,
    AVG(discount) as avg_discount_rate,
    AVG(net_amount) as avg_order_value
FROM cleaned_sales
WHERE status = 'completed'
GROUP BY 
    CASE 
        WHEN discount = 0 THEN 'No Discount'
        WHEN discount < 0.1 THEN 'Low Discount (<10%)'
        WHEN discount < 0.2 THEN 'Medium Discount (10-20%)'
        ELSE 'High Discount (>20%)'
    END
ORDER BY order_count DESC;

-- ============================================================================
-- 11. TIME-BASED ANALYSIS - HOUR OF DAY (if timestamp available)
-- ============================================================================
-- Note: This query assumes order_date includes time component
-- Adjust based on your actual data structure
SELECT 
    DATE_FORMAT(order_date, '%Y-%m-%d') as order_day,
    COUNT(DISTINCT order_id) as daily_orders,
    SUM(net_amount) as daily_revenue
FROM cleaned_sales
WHERE status = 'completed'
GROUP BY DATE_FORMAT(order_date, '%Y-%m-%d')
ORDER BY order_day DESC
LIMIT 30;

-- ============================================================================
-- 12. SUMMARY STATISTICS
-- ============================================================================
-- Overall pipeline statistics
SELECT 
    COUNT(DISTINCT order_id) as total_orders,
    COUNT(DISTINCT customer_id) as total_customers,
    COUNT(DISTINCT product_id) as total_products,
    SUM(net_amount) as total_revenue,
    AVG(net_amount) as avg_order_value,
    SUM(quantity) as total_items_sold,
    MIN(order_date) as earliest_order,
    MAX(order_date) as latest_order,
    COUNT(DISTINCT region) as regions_served,
    COUNT(DISTINCT category) as categories
FROM cleaned_sales
WHERE status = 'completed';

