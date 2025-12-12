# CloudFront & Deployment Guide

## Overview

Phase 5 sets up CloudFront CDN to serve the Nuxt 4 dashboard with HTTPS, providing:
- Global content delivery
- HTTPS encryption
- Improved performance
- Cost-effective static hosting

## CloudFront Distribution

**Distribution ID**: `E190QHN21F2UDI`  
**Domain**: `d1r2o8o120gsnj.cloudfront.net`  
**HTTPS URL**: `https://d1r2o8o120gsnj.cloudfront.net`

## Deployment Process

### Step 1: Build Frontend

```bash
cd frontend
npm run build
```

This creates static files in `.output/public/`

### Step 2: Deploy to S3

```bash
./scripts/deploy-frontend.sh
```

This script:
- Builds the Nuxt application
- Uploads files to S3 dashboard bucket
- Sets appropriate cache headers
- Invalidates CloudFront cache

### Step 3: Verify Deployment

Check CloudFront status:
```bash
aws cloudfront get-distribution --id E190QHN21F2UDI --query 'Distribution.Status'
```

Access dashboard:
```
https://d1r2o8o120gsnj.cloudfront.net
```

## Configuration

### CloudFront Settings

- **Viewer Protocol**: Redirect HTTP to HTTPS
- **Default Root Object**: `index.html`
- **Error Pages**: 404 → `/index.html` (for SPA routing)
- **Price Class**: Use only North America and Europe
- **Compression**: Enabled
- **Cache TTL**: 1 day (86400 seconds)

### S3 Cache Headers

- **Static Assets**: `max-age=3600` (1 hour)
- **HTML Files**: `max-age=0, must-revalidate` (no cache)

## Environment Variables

Update your `.env` or `.env.created` file:

```bash
CLOUDFRONT_DISTRIBUTION_ID=E190QHN21F2UDI
CLOUDFRONT_DOMAIN=d1r2o8o120gsnj.cloudfront.net
CLOUDFRONT_URL=https://d1r2o8o120gsnj.cloudfront.net
```

## Deployment Scripts

### Full Deployment

```bash
./scripts/deploy-frontend.sh
```

This script handles:
1. Building the application
2. Uploading to S3
3. Invalidating CloudFront cache

### CloudFront Setup Only

```bash
./scripts/setup-cloudfront.sh
```

Creates CloudFront distribution if it doesn't exist.

## Troubleshooting

### Distribution Not Deployed

CloudFront distributions take 15-20 minutes to deploy. Check status:

```bash
aws cloudfront get-distribution --id E190QHN21F2UDI --query 'Distribution.Status'
```

### Cache Not Updating

After deploying, invalidate cache:

```bash
aws cloudfront create-invalidation \
    --distribution-id E190QHN21F2UDI \
    --paths "/*"
```

### 404 Errors

Ensure:
- `index.html` exists in S3 root
- Custom error response configured (404 → 200 with `/index.html`)
- SPA routing is working

## Cost Considerations

- **CloudFront**: First 1TB data transfer out free per month
- **S3**: Storage and requests (minimal for static site)
- **Data Transfer**: After free tier, $0.085 per GB

## Next Steps

After CloudFront is deployed:

1. ✅ Verify dashboard loads at HTTPS URL
2. ✅ Test all routes and navigation
3. ✅ Verify API integration (if configured)
4. ➡️ Proceed to Phase 6: QuickSight Integration & Documentation

