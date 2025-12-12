<template>
  <ClientOnly>
    <div class="h-64">
      <Line
        v-if="chartData && chartData.labels && chartData.labels.length > 0"
        :data="chartData"
        :options="chartOptions"
      />
      <div v-else class="flex items-center justify-center h-full text-gray-500">
        Loading chart...
      </div>
    </div>
    <template #fallback>
      <div class="h-64 flex items-center justify-center text-gray-500">
        Loading chart...
      </div>
    </template>
  </ClientOnly>
</template>

<script setup lang="ts">
import { Line } from 'vue-chartjs'
import {
  Chart as ChartJS,
  CategoryScale,
  LinearScale,
  PointElement,
  LineElement,
  Title,
  Tooltip,
  Legend
} from 'chart.js'
import { watch } from 'vue'

ChartJS.register(
  CategoryScale,
  LinearScale,
  PointElement,
  LineElement,
  Title,
  Tooltip,
  Legend
)

interface Props {
  data: {
    labels: string[]
    values: number[]
  }
}

const props = defineProps<Props>()

console.log('[RevenueChart] Props received:', props)
console.log('[RevenueChart] Props.data:', props.data)
console.log('[RevenueChart] Props.data?.labels:', props.data?.labels)
console.log('[RevenueChart] Props.data?.values:', props.data?.values)

const chartData = computed(() => {
  console.log('[RevenueChart] Computing chartData, props.data:', props.data)
  
  if (!props.data || !props.data.labels || !props.data.values) {
    console.warn('[RevenueChart] Missing data - data:', props.data)
    return null
  }
  
  const data = {
    labels: props.data.labels,
    datasets: [
      {
        label: 'Revenue ($)',
        data: props.data.values,
        borderColor: 'rgb(99, 102, 241)',
        backgroundColor: 'rgba(99, 102, 241, 0.1)',
        tension: 0.4,
        fill: true
      }
    ]
  }
  
  console.log('[RevenueChart] Chart data computed:', data)
  return data
})

watch(() => chartData.value, (newVal) => {
  console.log('[RevenueChart] chartData changed:', newVal)
}, { immediate: true })

const chartOptions = {
  responsive: true,
  maintainAspectRatio: false,
  plugins: {
    legend: {
      display: true,
      position: 'bottom' as const
    }
  },
  scales: {
    y: {
      beginAtZero: true,
      ticks: {
        callback: function(value: any) {
          return '$' + value.toLocaleString()
        }
      }
    }
  }
}
</script>

