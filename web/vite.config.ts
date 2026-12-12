import { defineConfig } from 'vite';
import react from '@vitejs/plugin-react';
import tailwindcss from '@tailwindcss/vite';
import basicSsl from '@vitejs/plugin-basic-ssl';

/** Read a shell variable without the Node type definitions. */
function shellVariable(name: string): string | undefined {
  const env = (globalThis as { process?: { env?: Record<string, string | undefined> } })
    .process?.env;
  return env?.[name];
}

// Where the dev server sends /api calls. The API stays on plain http on this
// computer; the browser only sees the https page, so there is no mixed content.
const devApiTarget = shellVariable('VITE_DEV_API_PROXY') ?? 'http://127.0.0.1:4000';

// Without this, the dev server listens on localhost only. `npm run dev:phone`
// adds --host 0.0.0.0 on the command line, so a phone can reach it.
const devHost = shellVariable('VITE_DEV_HOST');

export default defineConfig({
  plugins: [react(), tailwindcss(), basicSsl()],
  server: {
    ...(devHost ? { host: devHost } : {}),
    port: 5173,
    proxy: {
      '/api': { target: devApiTarget, changeOrigin: true },
    },
  },
  preview: {
    proxy: {
      '/api': { target: devApiTarget, changeOrigin: true },
    },
  },
});
