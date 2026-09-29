module.exports = {
  content: [
    './public/*.html',
    './app/helpers/**/*.rb',
    './app/javascript/**/*.js',
    './app/views/**/*.{erb,haml,html,slim}',
    './app/components/**/*.{erb,rb}'
  ],
  theme: {
    extend: {
      listStyleType: {
        square: 'square',
      },
      fontFamily: {
        // VT323 is the voice of the machine: brand, titles, the prompt.
        display: ['VT323', '"Courier New"', 'monospace'],
        // IBM Plex Mono carries everything you actually read.
        mono: ['"IBM Plex Mono"', 'ui-monospace', 'SFMono-Regular', 'Menlo', 'Consolas', 'monospace'],
      },
      fontSize: {
        xs: ['0.75rem', { lineHeight: '1.1rem' }],
        sm: ['0.8125rem', { lineHeight: '1.25rem' }],
        base: ['0.9375rem', { lineHeight: '1.55rem' }],
        lg: ['1.0625rem', { lineHeight: '1.65rem' }],
        xl: ['1.25rem', { lineHeight: '1.7rem' }],
        '2xl': ['1.5rem', { lineHeight: '1.9rem' }],
        '3xl': ['1.875rem', { lineHeight: '2.1rem' }],
        '4xl': ['2.25rem', { lineHeight: '2.4rem' }],
        '5xl': ['3rem', { lineHeight: '1' }],
      },
      keyframes: {
        blink: {
          '50%': { opacity: '0' },
        }
      },
      animation: {
        blink: 'blink 1s steps(1) infinite',
        spin: 'spin 3s steps(10, start) infinite'
      },
      colors: {
        // The palette lives as CSS custom properties in application.tailwind.css
        // so the builder and the app can share the same phosphor.
        'terminal-green': 'var(--accent)',
        term: {
          bg: 'var(--bg)',
          panel: 'var(--panel)',
          raised: 'var(--panel-2)',
          line: 'var(--line)',
          'line-strong': 'var(--line-strong)',
          fg: 'var(--fg)',
          dim: 'var(--fg-dim)',
          accent: 'var(--accent)',
          'accent-dim': 'var(--accent-dim)',
          'accent-bright': 'var(--accent-bright)',
          'accent-soft': 'var(--accent-soft)',
          amber: 'var(--amber)',
          danger: 'var(--danger)',
          info: 'var(--info)',
        },
      },
    },
  },
  variants: {
    extend: {
      padding: ['last']
    }
  },
  plugins: [
    require('@tailwindcss/forms'),
    require('@tailwindcss/aspect-ratio'),
    require('@tailwindcss/typography'),
  ]
}
