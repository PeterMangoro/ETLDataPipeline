<template>
  <ClientOnly>
    <div class="h-64">
      <Bar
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
import { Bar } from 'vue-chartjs'
import {
  Chart as ChartJS,
  CategoryScale,
  LinearScale,
  BarElement,
  Title,
  Tooltip,
  Legend
} from 'chart.js'
import { watch } from 'vue'

ChartJS.register(
  CategoryScale,
  LinearScale,
  BarElement,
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

console.log('[CategoryChart] Props received:', props)
console.log('[CategoryChart] Props.data:', props.data)

const chartData = computed(() => {
  console.log('[CategoryChart] Computing chartData, props.data:', props.data)
  
  if (!props.data || !props.data.labels || !props.data.values) {
    console.warn('[CategoryChart] Missing data - data:', props.data)
    return null
  }
  
  const data = {
    labels: props.data.labels,
    datasets: [
      {
        label: 'Revenue ($)',
        data: props.data.values,
        backgroundColor: [
          'rgba(99, 102, 241, 0.8)',
          'rgba(139, 92, 246, 0.8)',
          'rgba(236, 72, 153, 0.8)'
        ]
      }
    ]
  }
  
  console.log('[CategoryChart] Chart data computed:', data)
  return data
})

watch(() => chartData.value, (newVal) => {
  console.log('[CategoryChart] chartData changed:', newVal)
}, { immediate: true })

const chartOptions = {
  responsive: true,
  maintainAspectRatio: false,
  plugins: {
    legend: {
      display: false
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

