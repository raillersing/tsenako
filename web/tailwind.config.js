/** @type {import('tailwindcss').Config} */
module.exports = {
  content: ['./src/**/*.{ts,tsx}'],
  theme: {
    extend: {
      colors: {
        primary: {
          DEFAULT: '#14532d',
          light: '#eaf7ef',
          dark: '#0b3320',
        },
        warning: '#b45309',
        danger: '#b91c1c',
        surface: '#fcfcf9',
      },
      borderRadius: {
        DEFAULT: '12px',
      },
    },
  },
  plugins: [],
};
