export const useAnalytics = () => {
  const config = useRuntimeConfig()
  
  // Check if API is configured
  const hasApi = config.public.apiBaseUrl && 
                 config.public.apiBaseUrl !== config.public.cloudfrontUrl &&
                 config.public.apiBaseUrl.length > 0
  
  console.log('[useAnalytics] API Base URL:', config.public.apiBaseUrl)
  console.log('[useAnalytics] Has API:', hasApi)
  
  // Use real API if available, otherwise use mock data
  const { data, pending, error, refresh } = hasApi 
    ? useFetch<AnalyticsResponse>('/analytics', {
        baseURL: config.public.apiBaseUrl,
        default: () => loadMockData(),
        server: false,
        onResponseError({ response }) {
          console.warn('[useAnalytics] API error, using mock data:', response.status, response.statusText)
        }
      })
    : { 
        data: ref(loadMockData()), 
        pending: ref(false), 
        error: ref(null), 
        refresh: () => Promise.resolve() 
      }
  
  const analyticsData = computed(() => {
    if (hasApi && data.value && !error.value) {
      console.log('[useAnalytics] Using API data:', data.value)
      return data.value
    }
    console.log('[useAnalytics] Using mock data')
    return loadMockData()
  })
  
  // Transform data for components
  const stats = computed(() => {
    const currentData = analyticsData.value
    
    return [
      {
        label: 'Total Revenue',
        value: currentData.stats.totalRevenue,
        icon: '💰',
        trend: { type: 'up' as const, value: '+12%' }
      },
      {
        label: 'Total Orders',
        value: currentData.stats.totalOrders,
        icon: '📦',
        trend: { type: 'up' as const, value: '+8%' }
      },
      {
        label: 'Avg Order Value',
        value: currentData.stats.avgOrderValue,
        icon: '💵',
        trend: { type: 'down' as const, value: '-3%' }
      },
      {
        label: 'Active Products',
        value: currentData.stats.activeProducts,
        icon: '🛍️'
      }
    ]
  })
  
  const revenueData = computed(() => {
    const data = analyticsData.value.charts.revenue
    console.log('[useAnalytics] revenueData computed:', data)
    return data
  })
  
  const productData = computed(() => {
    const data = analyticsData.value.charts.products
    console.log('[useAnalytics] productData computed:', data)
    return data
  })
  
  const regionData = computed(() => {
    const data = analyticsData.value.charts.regions
    console.log('[useAnalytics] regionData computed:', data)
    return data
  })
  
  const categoryData = computed(() => {
    const data = analyticsData.value.charts.categories
    console.log('[useAnalytics] categoryData computed:', data)
    return data
  })
  
  return {
    data: analyticsData,
    stats,
    revenueData,
    productData,
    regionData,
    categoryData,
    pending,
    error,
    refresh,
    lastUpdate: computed(() => new Date())
  }
}

// Mock data function for fallback
function loadMockData(): AnalyticsResponse {
  return {
    stats: {
      totalRevenue: 125430.50,
      totalOrders: 1245,
      avgOrderValue: 100.75,
      activeProducts: 8
    },
    charts: {
      revenue: {
        labels: ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun'],
        values: [15000, 18000, 22000, 21000, 25000, 24430]
      },
      products: {
        labels: ['Laptop', 'Monitor', 'Keyboard', 'Mouse', 'Desk'],
        values: [45000, 35000, 20000, 15000, 10430]
      },
      regions: {
        labels: ['North', 'South', 'East', 'West', 'Central'],
        values: [30000, 28000, 25000, 22000, 20430]
      },
      categories: {
        labels: ['Electronics', 'Furniture', 'Office Supplies'],
        values: [115000, 8000, 2430]
      }
    }
  }
}

// TypeScript interfaces
interface AnalyticsResponse {
  stats: {
    totalRevenue: number
    totalOrders: number
    avgOrderValue: number
    activeProducts: number
  }
  charts: {
    revenue: { labels: string[]; values: number[] }
    products: { labels: string[]; values: number[] }
    regions: { labels: string[]; values: number[] }
    categories: { labels: string[]; values: number[] }
  }
}

