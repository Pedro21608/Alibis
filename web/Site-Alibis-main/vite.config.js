// Copyright (c) 2026 Artur Borges de Carvalho (Borges-AC)
// Licensed under the Apache License, Version 2.0. See LICENSE file in the project root.

import { copyFileSync } from 'node:fs'
import { resolve } from 'node:path'
import { defineConfig } from 'vite'
import react from '@vitejs/plugin-react'

export default defineConfig({
  plugins: [
    react(),
    {
      name: 'copy-license-notices',
      writeBundle() {
        for (const file of ['LICENSE', 'NOTICE']) {
          copyFileSync(resolve(process.cwd(), file), resolve(process.cwd(), 'dist', file))
        }
      }
    }
  ]
})
