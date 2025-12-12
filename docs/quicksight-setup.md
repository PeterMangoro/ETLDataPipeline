# QuickSight Setup Guide

## Overview

Amazon QuickSight provides interactive dashboards and visualizations for your sales analytics data. This guide walks you through connecting QuickSight to your Athena data source and creating dashboards.

## Prerequisites

- Phase 3 completed (Athena database and tables created)
- QuickSight account (free tier available)
- Data processed through ETL pipeline

## Step 1: Set Up QuickSight Account

1. **Sign in to AWS Console**
2. **Navigate to QuickSight**
   - Search for "QuickSight" in AWS Console
   - Click "Sign up for QuickSight" if not already signed up
3. **Choose Edition**
   - Select "Standard Edition" (free tier)
   - Choose your region (should match your Athena region)
4. **Complete Setup**
   - Authorize QuickSight to access AWS services
   - Grant permissions for S3 and Athena

## Step 2: Create Data Source

1. **Open QuickSight Console**
2. **Go to "Manage Data" → "New Data Set"**
3. **Select Data Source**
   - Choose "Athena" as data source
4. **Configure Connection**
   - **Data source name**: `Sales Analytics Athena`
   - **Athena workgroup**: `primary` (or your workgroup)
   - **Catalog**: `AwsDataCatalog`
   - **Database**: `sales_analytics`
   - Click "Validate connection"
   - Click "Create data source"

## Step 3: Select Table

1. **Choose Table**
   - Select `cleaned_sales` table
2. **Import to SPICE** (Optional)
   - SPICE provides faster performance
   - For small datasets (< 25M rows), enable SPICE
   - Click "Edit/Preview data"
3. **Configure Fields**
   - Verify all fields are imported correctly
   - Set data types if needed
   - Click "Save & visualize"

## Step 4: Create Visualizations

### Dashboard 1: Revenue Overview

**Visualizations to Create:**

1. **Total Revenue (KPI)**
   - Visual type: Key performance indicator (KPI)
   - Field: `net_amount` (Sum)
   - Format: Currency ($)

2. **Revenue by Month (Line Chart)**
   - Visual type: Line chart
   - X-axis: `year`, `month` (grouped)
   - Y-axis: `net_amount` (Sum)
   - Format: Currency

3. **Top Products (Bar Chart)**
   - Visual type: Horizontal bar chart
   - Y-axis: `product_name`
   - X-axis: `net_amount` (Sum)
   - Sort: Descending
   - Limit: Top 10

4. **Revenue by Region (Pie Chart)**
   - Visual type: Pie chart
   - Group by: `region`
   - Value: `net_amount` (Sum)

### Dashboard 2: Product Performance

**Visualizations:**

1. **Product Revenue Table**
   - Visual type: Table
   - Columns: `product_name`, `category`, `net_amount` (Sum), `quantity` (Sum)
   - Sort by revenue descending

2. **Category Performance (Bar Chart)**
   - Visual type: Vertical bar chart
   - X-axis: `category`
   - Y-axis: `net_amount` (Sum)

3. **Product Sales Trend**
   - Visual type: Line chart
   - X-axis: `order_date`
   - Y-axis: `net_amount` (Sum)
   - Group by: `product_name` (top 5)

### Dashboard 3: Regional Analysis

**Visualizations:**

1. **Regional Revenue Map** (if geospatial data available)
   - Visual type: Geographic map
   - Location: `region`
   - Size: `net_amount` (Sum)

2. **Regional Comparison (Bar Chart)**
   - Visual type: Grouped bar chart
   - X-axis: `region`
   - Y-axis: `net_amount` (Sum), `order_count` (Count distinct)

3. **Customer Distribution by Region**
   - Visual type: Donut chart
   - Group by: `region`
   - Value: `customer_id` (Count distinct)

## Step 5: Create Dashboard

1. **Arrange Visualizations**
   - Drag and drop visuals onto canvas
   - Resize and position as needed
   - Add filters (date range, region, category)

2. **Add Filters**
   - **Date Range Filter**: Filter by `order_date`
   - **Region Filter**: Filter by `region`
   - **Status Filter**: Filter by `status` (show only completed)

3. **Format Dashboard**
   - Add title: "Sales Analytics Dashboard"
   - Choose color scheme
   - Add company logo (optional)

4. **Save Dashboard**
   - Click "Publish"
   - Name: "Sales Analytics - Overview"
   - Set permissions (who can view)

## Step 6: Share Dashboard

1. **Share Options**
   - **Share with users**: Add specific AWS users
   - **Share via email**: Send dashboard link
   - **Embed in application**: Get embed URL (requires QuickSight Enterprise)

2. **Set Permissions**
   - View-only access for most users
   - Edit access for administrators

## Sample QuickSight Queries

QuickSight uses the same Athena data source, so you can create calculated fields:

### Calculated Fields

1. **Profit Margin**
   ```
   (net_amount - (unit_price * quantity * 0.7)) / net_amount * 100
   ```
   (Assuming 70% cost of goods sold)

2. **Days Since Order**
   ```
   dateDiff(order_date, now(), DAY)
   ```

3. **Order Size Category**
   ```
   ifelse(net_amount < 100, "Small", 
          ifelse(net_amount < 500, "Medium", "Large"))
   ```

## Best Practices

1. **Use SPICE** for frequently accessed data
2. **Set up Auto-refresh** for near real-time data
3. **Create multiple dashboards** for different audiences
4. **Use filters** to make dashboards interactive
5. **Optimize visuals** - limit to essential metrics
6. **Document** your dashboards with descriptions

## Cost Considerations

- **QuickSight Standard**: Free for up to 5 users
- **SPICE Capacity**: 10GB free, then $0.25/GB/month
- **Author Users**: First 5 free, then $5/user/month

## Troubleshooting

### Data Source Connection Issues

- Verify Athena permissions in IAM
- Check Athena table exists and has data
- Verify database name matches exactly

### No Data Showing

- Run a test query in Athena first
- Check date filters aren't excluding all data
- Verify SPICE import completed (if using SPICE)

### Performance Issues

- Use SPICE for better performance
- Limit date ranges in filters
- Reduce number of visuals per dashboard

## Next Steps

After creating QuickSight dashboards:

1. ✅ Test all visualizations
2. ✅ Verify filters work correctly
3. ✅ Share with stakeholders
4. ✅ Document dashboard purposes
5. ➡️ Complete project documentation

