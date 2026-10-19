/** @type {import('tailwindcss').Config} */
module.exports = {
  content: ['./src/**/*.{ts,tsx}'],
  theme: {
    extend: {
      colors: {
        primary: {
          DEFAULT: '#0e3b26',
          dark: '#082417',
          soft: '#175033',
        },
        accent: {
          DEFAULT: '#c6f24e',
          dim: '#a8d63e',
        },
        ink: {
          DEFAULT: '#101513',
          mute: '#5b675f',
          faint: '#9aa69f',
        },
        paper: {
          DEFAULT: '#f4f2ea',
          tint: '#eceade',
        },
      },
      fontFamily: {
        sans: ['var(--font-inter)', 'system-ui', 'sans-serif'],
        display: ['var(--font-grotesk)', 'var(--font-inter)', 'sans-serif'],
      },
      borderRadius: {
        xl: '1.25rem',
        '2xl': '1.75rem',
        '3xl': '2.5rem',
      },
      boxShadow: {
        soft: '0 8px 30px rgb(16 40 28 / 0.10)',
        lift: '0 18px 50px -12px rgb(16 40 28 / 0.28)',
        nav: '0 12px 40px -8px rgb(16 40 28 / 0.35)',
      },
      transitionTimingFunction: {
        out: 'cubic-bezier(0.22, 1, 0.36, 1)',
      },
      keyframes: {
        'fade-up': {
          '0%': { opacity: '0', transform: 'translateY(14px)' },
          '100%': { opacity: '1', transform: 'translateY(0)' },
        },
        'fade-in': {
          '0%': { opacity: '0' },
          '100%': { opacity: '1' },
        },
        'scale-in': {
          '0%': { opacity: '0', transform: 'scale(0.97)' },
          '100%': { opacity: '1', transform: 'scale(1)' },
        },
        blob: {
          '0%, 100%': { transform: 'translate(0, 0) scale(1)' },
          '33%': { transform: 'translate(24px, -18px) scale(1.06)' },
          '66%': { transform: 'translate(-16px, 14px) scale(0.97)' },
        },
      },
      animation: {
        'fade-up': 'fade-up 0.6s cubic-bezier(0.22,1,0.36,1) both',
        'fade-in': 'fade-in 0.5s ease-out both',
        'scale-in': 'scale-in 0.35s cubic-bezier(0.22,1,0.36,1) both',
        blob: 'blob 14s ease-in-out infinite',
      },
    },
  },
  plugins: [],
};
