<template>
  <UCard>
    <div class="flex items-center justify-between">
      <div>
        <p class="text-sm font-medium text-gray-600 dark:text-gray-400 mb-1">
          {{ label }}
        </p>
        <p class="text-3xl font-bold text-gray-900 dark:text-white">
          {{ formattedValue }}
        </p>
        <div v-if="trend" class="flex items-center mt-2">
          <UIcon
            :name="trend.type === 'up' ? 'i-lucide-trending-up' : 'i-lucide-trending-down'"
            :class="trend.type === 'up' ? 'text-green-600' : 'text-red-600'"
            class="w-4 h-4 mr-1"
          />
          <span :class="trend.type === 'up' ? 'text-green-600' : 'text-red-600'">
            {{ trend.value }}
          </span>
          <span class="text-gray-500 dark:text-gray-400 text-sm ml-2">vs last month</span>
        </div>
      </div>
      <div v-if="icon" class="text-4xl opacity-20">
        {{ icon }}
      </div>
    </div>
  </UCard>
</template>

<script setup lang="ts">
interface Trend {
  type: 'up' | 'down'
  value: string
}

interface Props {
  label: string
  value: string | number
  icon?: string
  trend?: Trend
}

const props = defineProps<Props>()

const formattedValue = computed(() => {
  if (typeof props.value === 'number') {
    if (props.value >= 1000) {
      return '$' + props.value.toLocaleString('en-US', {
        minimumFractionDigits: 2,
        maximumFractionDigits: 2
      })
    }
    return props.value.toLocaleString()
  }
  return props.value
})
</script>

