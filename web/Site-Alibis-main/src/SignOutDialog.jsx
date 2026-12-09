// Copyright (c) 2026 Artur Borges de Carvalho (Borges-AC)
// Licensed under the Apache License, Version 2.0. See LICENSE file in the project root.

export default function SignOutDialog({ onCancel, onConfirm, loading }) {
  return (
    <div className="fixed inset-0 z-[100] flex items-center justify-center bg-[#06152c]/60 px-5 py-8 backdrop-blur-sm">
      <section
        role="dialog"
        aria-modal="true"
        aria-labelledby="sign-out-heading"
        aria-describedby="sign-out-description"
        className="w-full max-w-md rounded-3xl border border-[var(--surface-border)] bg-[var(--surface)] p-7 text-[var(--page-text)] shadow-[0_30px_90px_rgba(4,16,36,0.3)]"
      >
        <p className="text-xs font-semibold uppercase tracking-[0.2em] text-secondary">Sessão Alibis</p>
        <h2 id="sign-out-heading" className="mt-3 text-2xl font-semibold">Quer sair da sua conta?</h2>
        <p id="sign-out-description" className="mt-3 text-sm leading-6 text-secondary">
          Você será desconectado e voltará à página inicial. Seus dados continuam salvos.
        </p>
        <div className="mt-7 flex flex-col-reverse gap-3 sm:flex-row sm:justify-end">
          <button
            type="button"
            onClick={onCancel}
            disabled={loading}
            className="btn-soft rounded-xl px-5 py-3 text-sm font-semibold disabled:opacity-60"
          >
            Continuar conectado
          </button>
          <button
            type="button"
            onClick={onConfirm}
            disabled={loading}
            className="btn-primary rounded-xl px-5 py-3 text-sm font-semibold disabled:cursor-wait disabled:opacity-60"
          >
            {loading ? 'Saindo...' : 'Sair da conta'}
          </button>
        </div>
      </section>
    </div>
  )
}