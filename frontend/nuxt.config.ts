// https://nuxt.com/docs/api/configuration/nuxt-config
import tailwindcss from "@tailwindcss/vite";

export default defineNuxtConfig({
  modules: [
    '@nuxt/eslint',
    '@nuxt/ui'
  ],
  vite: {
    plugins: [tailwindcss()],
  },
  devtools: {
    enabled: true
  },

  css: ['~/assets/css/main.css'],

  routeRules: {
    '/': { prerender: true }
  },

  compatibilityDate: '2025-01-15',

  // Runtime config for API endpoints
  runtimeConfig: {
    // Private (server-side only)
    apiSecret: process.env.API_SECRET,
    
    // Public (exposed to client)
    public: {
      apiBaseUrl: process.env.API_BASE_URL || 'https://t31qg9w7w2.execute-api.us-east-1.amazonaws.com/prod',
      cloudfrontUrl: process.env.CLOUDFRONT_URL || 'https://d1du5nvx9lhzdt.cloudfront.net',
      environment: process.env.NODE_ENV || 'development'
    }
  },

  eslint: {
    config: {
      stylistic: {
        commaDangle: 'never',
        braceStyle: '1tbs'
      }
    }
  }
})
