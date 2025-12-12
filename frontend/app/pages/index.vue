<template>
  <div class="container mx-auto px-4 py-8">
    <!-- Header -->
    <UPageHero
      title="📊 E-Commerce Sales Analytics"
      description="Real-time insights powered by AWS Data Pipeline"
    >
      <template #trailing>
        <div v-if="lastUpdate" class="text-sm text-gray-500 dark:text-gray-400">
          Last updated: {{ formatDate(lastUpdate) }}
        </div>
      </template>
    </UPageHero>

    <!-- Stats Grid -->
    <div class="grid grid-cols-1 md:grid-cols-2 lg:grid-cols-4 gap-6 mb-8 mt-8">
      <StatsCard
        v-for="stat in stats"
        :key="stat.label"
        :label="stat.label"
        :value="stat.value"
        :icon="stat.icon"
        :trend="stat.trend"
      />
    </div>

    <!-- Charts Grid -->
    <div class="grid grid-cols-1 lg:grid-cols-2 gap-6 mb-8">
      <UCard>
        <template #header>
          <h3 class="text-xl font-semibold">Revenue by Month</h3>
        </template>
        <RevenueChart v-if="revenueData && revenueData.labels" :data="revenueData" />
        <div v-else class="h-64 flex items-center justify-center text-gray-500">
          No data available
        </div>
      </UCard>

      <UCard>
        <template #header>
          <h3 class="text-xl font-semibold">Top Products</h3>
        </template>
        <ProductChart v-if="productData && productData.labels" :data="productData" />
        <div v-else class="h-64 flex items-center justify-center text-gray-500">
          No data available
        </div>
      </UCard>

      <UCard>
        <template #header>
          <h3 class="text-xl font-semibold">Sales by Region</h3>
        </template>
        <RegionChart v-if="regionData && regionData.labels" :data="regionData" />
        <div v-else class="h-64 flex items-center justify-center text-gray-500">
          No data available
        </div>
      </UCard>

      <UCard>
        <template #header>
          <h3 class="text-xl font-semibold">Category Performance</h3>
        </template>
        <CategoryChart v-if="categoryData && categoryData.labels" :data="categoryData" />
        <div v-else class="h-64 flex items-center justify-center text-gray-500">
          No data available
        </div>
      </UCard>
    </div>

    <!-- Loading State -->
    <LoadingSpinner v-if="pending" />

    <!-- Error State -->
    <UAlert
      v-if="error"
      color="error"
      variant="soft"
      title="Error Loading Data"
      :description="error.message || 'Failed to fetch analytics data'"
      class="mb-4"
    />

    <!-- Refresh Button -->
    <div class="text-center">
      <UButton
        @click="refresh()"
        :loading="pending"
        size="lg"
        color="primary"
      >
        {{ pending ? 'Loading...' : 'Refresh Data' }}
      </UButton>
    </div>
  </div>
</template>

<script setup lang="ts">
import { useAnalytics } from '~/composables/useAnalytics'
import  RevenueChart from '~/components/Analytics/RevenueChart.vue'
import  ProductChart from '~/components/Analytics/ProductChart.vue'
import  RegionChart from '~/components/Analytics/RegionChart.vue'
import  CategoryChart from '~/components/Analytics/CategoryChart.vue'

const {
  stats,
  revenueData,
  productData,
  regionData,
  categoryData,
  pending,
  error,
  lastUpdate,
  refresh
} = useAnalytics()

// Debug logging
console.log('[Index Page] revenueData:', revenueData.value)
console.log('[Index Page] productData:', productData.value)
console.log('[Index Page] regionData:', regionData.value)
console.log('[Index Page] categoryData:', categoryData.value)

watch([revenueData, productData, regionData, categoryData], ([rev, prod, reg, cat]) => {
  console.log('[Index Page] Chart data changed:')
  console.log('  revenueData:', rev)
  console.log('  productData:', prod)
  console.log('  regionData:', reg)
  console.log('  categoryData:', cat)
}, { immediate: true, deep: true })

// Note: Currently using mock data since API endpoint is not implemented
// When API is ready, uncomment the refresh logic below
onMounted(() => {
  console.log('[Index Page] Component mounted')
  console.log('[Index Page] revenueData on mount:', revenueData.value)
  
  // Only refresh if API is available
  // refresh()
  
  // Auto-refresh every 5 minutes (when API is ready)
  // const interval = setInterval(refresh, 300000)
  // onUnmounted(() => clearInterval(interval))
})

const formatDate = (date: Date) => {
  return new Intl.DateTimeFormat('en-US', {
    dateStyle: 'medium',
    timeStyle: 'short'
  }).format(date)
}

// Nuxt 4: Enhanced SEO
useSeoMeta({
  title: 'Sales Analytics Dashboard',
  description: 'Real-time e-commerce sales analytics and insights'
})
</script>
