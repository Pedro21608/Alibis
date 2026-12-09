// Copyright (c) 2026 Artur Borges de Carvalho (Borges-AC)
// Licensed under the Apache License, Version 2.0. See LICENSE file in the project root.

export function getPasswordStrength(password = '') {
  const checks = [
    { id: 'length', label: 'Pelo menos 8 caracteres', valid: password.length >= 8 },
    { id: 'number', label: 'Pelo menos 1 número', valid: /\d/.test(password) },
    { id: 'special', label: 'Pelo menos 1 caractere especial', valid: /[^A-Za-z0-9\s]/.test(password) }
  ]
  const score = checks.filter((check) => check.valid).length

  return {
    checks,
    score,
    label: score === 3 ? 'Forte' : score === 2 ? 'Média' : 'Fraca',
    isStrong: score === 3
  }
}