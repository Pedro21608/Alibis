// Copyright (c) 2026 Artur Borges de Carvalho (Borges-AC)
// Licensed under the Apache License, Version 2.0. See LICENSE file in the project root.

import { getPasswordStrength } from './passwordStrength'

const strengthColors = [
  'bg-red-500',
  'bg-amber-500',
  'bg-emerald-500'
]

export default function PasswordStrengthIndicator({ password }) {
  const { checks, score, label } = getPasswordStrength(password)
  const strengthColor = score === 3 ? strengthColors[2] : score === 2 ? strengthColors[1] : strengthColors[0]

  return (
    <div className="space-y-2" aria-live="polite">
      <div className="flex items-center justify-between gap-3 text-xs">
        <span className="text-secondary">Força da senha</span>
        <span className={`font-semibold ${score === 3 ? 'text-emerald-700 dark:text-emerald-300' : score === 2 ? 'text-amber-700 dark:text-amber-300' : 'text-red-700 dark:text-red-300'}`}>
          {label}
        </span>
      </div>
      <div className="flex gap-2" role="img" aria-label={`Força da senha: ${label.toLowerCase()}`}>
        {[1, 2, 3].map((level) => (
          <span
            key={level}
            className={`h-1.5 flex-1 rounded-full ${level <= score ? strengthColor : 'bg-[var(--surface-border)]'}`}
          />
        ))}
      </div>
      <ul className="grid gap-x-4 gap-y-1 text-xs text-secondary sm:grid-cols-2">
        {checks.map((check) => (
          <li key={check.id} className={check.valid ? 'text-emerald-700 dark:text-emerald-300' : ''}>
            <span aria-hidden="true">{check.valid ? '✓ ' : '○ '}</span>{check.label}
          </li>
        ))}
      </ul>
    </div>
  )
}