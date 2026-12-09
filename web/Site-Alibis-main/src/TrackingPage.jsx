// Copyright (c) 2026 Artur Borges de Carvalho (Borges-AC)
// Licensed under the Apache License, Version 2.0. See LICENSE file in the project root.

import { useState } from 'react'
import MapTracker from './MapTracker'
import PasswordStrengthIndicator from './PasswordStrengthIndicator'
import { getPasswordStrength } from './passwordStrength'

import triquetaClara from '../assets/triqueta_clara.png'
import triquetaEscura from '../assets/triqueta_escura.png'

export default function TrackingPage({
  currentUser,
  theme,
  onSignOut,
  onBack,
  profileName,
  profilePhotoUrl,
  newEmail,
  setNewEmail,
  newDisplayName,
  setNewDisplayName,
  newPassword,
  setNewPassword,
  newPasswordConfirmation,
  setNewPasswordConfirmation,
  currentPassword,
  setCurrentPassword,
  accountMessage,
  accountError,
  accountLoading,
  handleUpdateAccount,
  handleDeleteAccount
}) {
  const [confirmChanges, setConfirmChanges] = useState(false)
  const [showDeleteConfirmation, setShowDeleteConfirmation] = useState(false)
  const [deleteConfirmation, setDeleteConfirmation] = useState('')
  const [showNewPassword, setShowNewPassword] = useState(false)
  const [showNewPasswordConfirmation, setShowNewPasswordConfirmation] = useState(false)
  const [showMaintenance, setShowMaintenance] = useState(false)
  const logoIcon = theme === 'dark' ? triquetaEscura : triquetaClara
  const usesGoogle = currentUser.providerData.some((provider) => provider.providerId === 'google.com')
  const passwordEntryInvalid = Boolean(newPassword || newPasswordConfirmation) && (
    !getPasswordStrength(newPassword).isStrong || newPassword !== newPasswordConfirmation
  )

  return (
    <div className="relative animate-gradient min-h-screen">
      <div className="max-w-6xl mx-auto px-6 py-8">
        <header className="flex flex-col gap-6 rounded-[2.5rem] bg-[var(--surface)] p-6 shadow-[0_25px_60px_rgba(14,63,160,0.12)] ring-1 ring-[var(--surface-border)] sm:flex-row sm:items-center sm:justify-between">
          <div className="flex items-center gap-4">
            <div className="relative flex h-14 w-14 items-center justify-center overflow-hidden rounded-3xl border border-[rgba(255,255,255,0.72)] bg-[var(--surface)] shadow-sm shadow-[0_24px_70px_rgba(14,63,160,0.12)]">
              <img src={logoIcon} alt="Logo Alibis" className="h-9 w-9 object-contain" />
            </div>
            <div>
              <p className="text-xs uppercase tracking-[0.32em] text-secondary">Painel</p>
              <p className="text-xl font-semibold text-[var(--page-text)]">Rastreamento e conta</p>
            </div>
          </div>

          <div className="flex flex-wrap gap-3">
            <button
              type="button"
              onClick={onBack}
              className="btn-soft rounded-full px-4 py-3 text-sm font-semibold"
            >
              Voltar ao site
            </button>
            <button
              type="button"
              onClick={onSignOut}
              className="btn-soft rounded-full px-4 py-3 text-sm font-semibold"
            >
              Sair da conta
            </button>
          </div>
        </header>

        <main className="mt-10 space-y-8">
          <section className="space-y-6">
            <div className="rounded-[2.5rem] bg-[var(--surface)] p-8 shadow-[0_25px_60px_rgba(14,63,160,0.12)] ring-1 ring-[var(--surface-border)]">
              <div className="flex flex-col gap-4 sm:flex-row sm:items-center sm:justify-between">
                <div>
                  <p className="text-xs uppercase tracking-[0.28em] text-secondary">Usuário</p>
                  <h1 className="mt-3 text-3xl font-semibold text-[var(--page-text)]">{profileName || currentUser.email}</h1>
                  <p className="mt-2 text-sm text-secondary">Acompanhe o dispositivo e atualize suas configurações nesta página.</p>
                </div>
                <div className="rounded-full bg-[var(--panel-bg)] px-4 py-2 text-sm font-semibold text-[var(--page-text)]">Device 01</div>
              </div>
            </div>

            <div className="rounded-[2.5rem] overflow-hidden bg-[var(--surface)] shadow-[0_25px_60px_rgba(14,63,160,0.12)] ring-1 ring-[var(--surface-border)]">
              <div className="bg-[var(--panel-bg)] px-8 py-6">
                <p className="text-xs uppercase tracking-[0.28em] text-secondary">Rastreamento em tempo real</p>
                <h2 className="mt-3 text-2xl font-semibold text-[var(--page-text)]">Mapa ao vivo</h2>
                <p className="mt-2 text-sm text-secondary">Visualize a posição atual do seu dispositivo enviado pelo Firebase.</p>
              </div>
              <div className="p-8">
                <MapTracker />
              </div>
            </div>
          </section>

          <section className="space-y-6">
            <div className="rounded-[2.5rem] bg-[var(--surface)] p-8 shadow-[0_25px_60px_rgba(14,63,160,0.12)] ring-1 ring-[var(--surface-border)]">
              <div className="flex flex-col gap-4 sm:flex-row sm:items-center sm:justify-between">
                <div>
                  <p className="text-xs uppercase tracking-[0.28em] text-secondary">Conta</p>
                  <h2 className="mt-3 text-2xl font-semibold text-[var(--page-text)]">Manutenção</h2>
                  <p className="mt-2 text-sm text-secondary">Atualize os dados de acesso e o nome da conta.</p>
                </div>
                <div className="flex items-center gap-4">
                  {profilePhotoUrl && <img src={profilePhotoUrl} alt="Foto vinculada à conta Google" className="h-12 w-12 rounded-full object-cover" />}
                  <button
                    type="button"
                    onClick={() => setShowMaintenance((visible) => !visible)}
                    aria-expanded={showMaintenance}
                    aria-controls="maintenance-panel"
                    className="btn-soft rounded-xl px-5 py-3 text-sm font-semibold"
                  >
                    {showMaintenance ? 'Ocultar manutenção' : 'Mostrar manutenção'}
                  </button>
                </div>
              </div>

              <div id="maintenance-panel" className="mt-6" hidden={!showMaintenance}>
              <div aria-live="polite" aria-atomic="true">
                {accountError && <p role="alert" className="rounded-3xl bg-[var(--message-error-bg)] px-4 py-3 text-sm text-[var(--message-error-text)]">{accountError}</p>}
                {accountMessage && <p role="status" className="rounded-3xl bg-[var(--message-success-bg)] px-4 py-3 text-sm text-[var(--message-success-text)]">{accountMessage}</p>}
              </div>

              <form onSubmit={handleUpdateAccount} className="mt-6 grid gap-6 lg:grid-cols-2">
                <div className="grid gap-2">
                  <label className="text-sm text-secondary" htmlFor="account-email">Novo email</label>
                  <input
                    id="account-email"
                    name="account-email"
                    type="email"
                    value={newEmail}
                    onChange={(event) => {
                      setNewEmail(event.target.value)
                      setConfirmChanges(false)
                    }}
                    className="w-full rounded-[1.5rem] border border-[var(--surface-border)] bg-[var(--surface)] px-4 py-3 text-[var(--text-primary)] outline-none focus:border-[var(--button-primary)] focus:ring-2 focus:ring-[rgba(110,180,255,0.24)]"
                    placeholder="email@exemplo.com"
                    autoComplete="email"
                  />
                </div>

                <div className="grid gap-2">
                  <label className="text-sm text-secondary" htmlFor="account-name">Novo nome</label>
                  <input
                    id="account-name"
                    name="account-name"
                    type="text"
                    value={newDisplayName}
                    onChange={(event) => {
                      setNewDisplayName(event.target.value)
                      setConfirmChanges(false)
                    }}
                    className="w-full rounded-[1.5rem] border border-[var(--surface-border)] bg-[var(--surface)] px-4 py-3 text-[var(--text-primary)] outline-none focus:border-[var(--button-primary)] focus:ring-2 focus:ring-[rgba(110,180,255,0.24)]"
                    placeholder="Seu nome"
                    autoComplete="name"
                  />
                </div>

                <div className="grid gap-2">
                  <label className="text-sm text-secondary" htmlFor="account-new-password">Nova senha</label>
                  <div className="space-y-3">
                    <div className="relative">
                      <input
                        id="account-new-password"
                        name="account-new-password"
                        type={showNewPassword ? 'text' : 'password'}
                        value={newPassword}
                        onChange={(event) => {
                          setNewPassword(event.target.value)
                          setConfirmChanges(false)
                        }}
                        className="w-full rounded-[1.5rem] border border-[var(--surface-border)] bg-[var(--surface)] px-4 py-3 pr-24 text-[var(--text-primary)] outline-none focus:border-[var(--button-primary)] focus:ring-2 focus:ring-[rgba(110,180,255,0.24)]"
                        placeholder="8+ caracteres, número e símbolo"
                        autoComplete="new-password"
                      />
                      <button
                        type="button"
                        onClick={() => setShowNewPassword((visible) => !visible)}
                        className="absolute right-3 top-1/2 -translate-y-1/2 rounded-full bg-[var(--panel-bg)] px-3 py-2 text-xs font-semibold text-[var(--button-primary)]"
                        aria-label={showNewPassword ? 'Ocultar nova senha' : 'Mostrar nova senha'}
                      >
                        {showNewPassword ? 'Ocultar' : 'Mostrar'}
                      </button>
                    </div>
                    <PasswordStrengthIndicator password={newPassword} />
                  </div>
                </div>

                <div className="grid gap-2">
                  <label className="text-sm text-secondary" htmlFor="account-new-password-confirmation">Confirmar nova senha</label>
                  <div className="space-y-2">
                    <div className="relative">
                      <input
                        id="account-new-password-confirmation"
                        name="account-new-password-confirmation"
                        type={showNewPasswordConfirmation ? 'text' : 'password'}
                        value={newPasswordConfirmation}
                        onChange={(event) => {
                          setNewPasswordConfirmation(event.target.value)
                          setConfirmChanges(false)
                        }}
                        className="w-full rounded-[1.5rem] border border-[var(--surface-border)] bg-[var(--surface)] px-4 py-3 pr-24 text-[var(--text-primary)] outline-none focus:border-[var(--button-primary)] focus:ring-2 focus:ring-[rgba(110,180,255,0.24)]"
                        placeholder="Repita a nova senha"
                        autoComplete="new-password"
                      />
                      <button
                        type="button"
                        onClick={() => setShowNewPasswordConfirmation((visible) => !visible)}
                        className="absolute right-3 top-1/2 -translate-y-1/2 rounded-full bg-[var(--panel-bg)] px-3 py-2 text-xs font-semibold text-[var(--button-primary)]"
                        aria-label={showNewPasswordConfirmation ? 'Ocultar confirmação da nova senha' : 'Mostrar confirmação da nova senha'}
                      >
                        {showNewPasswordConfirmation ? 'Ocultar' : 'Mostrar'}
                      </button>
                    </div>
                    {newPasswordConfirmation && (
                      <p className={`text-xs ${newPassword === newPasswordConfirmation ? 'text-emerald-700 dark:text-emerald-300' : 'text-red-700 dark:text-red-300'}`} role="status">
                        {newPassword === newPasswordConfirmation ? 'As senhas coincidem.' : 'As senhas ainda não coincidem.'}
                      </p>
                    )}
                  </div>
                </div>

                {!usesGoogle && <div className="grid gap-2">
                  <label className="text-sm text-secondary" htmlFor="account-current-password">Senha atual</label>
                  <input
                    id="account-current-password"
                    name="account-current-password"
                    type="password"
                    value={currentPassword}
                    onChange={(event) => setCurrentPassword(event.target.value)}
                    className="w-full rounded-[1.5rem] border border-[var(--surface-border)] bg-[var(--surface)] px-4 py-3 text-[var(--text-primary)] outline-none focus:border-[var(--button-primary)] focus:ring-2 focus:ring-[rgba(110,180,255,0.24)]"
                    placeholder="Confirme sua senha atual"
                    autoComplete="current-password"
                  />
                </div>}

                <label className="flex items-start gap-3 rounded-xl border border-[var(--surface-border)] bg-[var(--panel-bg)] p-4 text-sm text-secondary lg:col-span-2">
                  <input
                    type="checkbox"
                    checked={confirmChanges}
                    onChange={(event) => setConfirmChanges(event.target.checked)}
                    className="mt-1 h-4 w-4 accent-[var(--button-primary)]"
                  />
                  <span>Revisei os dados e confirmo que quero salvar estas alterações.</span>
                </label>

                <div className="grid gap-4 sm:grid-cols-2 lg:col-span-2">
                  <button
                    type="submit"
                    disabled={accountLoading || !confirmChanges || passwordEntryInvalid}
                    className="btn-primary w-full rounded-[1.5rem] px-6 py-4 text-base font-semibold"
                  >
                    {accountLoading ? 'Salvando...' : 'Salvar alterações'}
                  </button>
                  <button
                    type="button"
                    onClick={() => {
                      setShowDeleteConfirmation(true)
                      setDeleteConfirmation('')
                    }}
                    className="w-full rounded-[1.5rem] border border-red-500/40 px-6 py-4 text-base font-semibold text-red-700 transition hover:bg-red-50 dark:text-red-300 dark:hover:bg-red-950/30"
                  >
                    Excluir conta
                  </button>
                </div>
              </form>

              {showDeleteConfirmation && (
                <div className="mt-6 rounded-2xl border border-red-500/40 bg-red-50/70 p-5 dark:bg-red-950/20" role="group" aria-labelledby="delete-account-heading">
                  <h3 id="delete-account-heading" className="font-semibold text-red-800 dark:text-red-200">Excluir conta permanentemente</h3>
                  <p className="mt-2 text-sm text-red-800/90 dark:text-red-200/90">Esta ação não pode ser desfeita. Para continuar, digite EXCLUIR no campo abaixo.</p>
                  <label htmlFor="delete-account-confirmation" className="visually-hidden">Digite EXCLUIR para confirmar</label>
                  <input
                    id="delete-account-confirmation"
                    value={deleteConfirmation}
                    onChange={(event) => setDeleteConfirmation(event.target.value)}
                    className="mt-4 w-full rounded-xl border border-red-500/40 bg-[var(--surface)] px-4 py-3 text-[var(--text-primary)] outline-none focus:ring-2 focus:ring-red-500"
                    placeholder="Digite EXCLUIR"
                    autoComplete="off"
                  />
                  <div className="mt-4 flex flex-wrap gap-3">
                    <button
                      type="button"
                      onClick={() => handleDeleteAccount(deleteConfirmation)}
                      disabled={accountLoading || deleteConfirmation !== 'EXCLUIR'}
                      className="rounded-xl bg-red-700 px-5 py-3 text-sm font-semibold text-white transition hover:bg-red-800 disabled:cursor-not-allowed disabled:opacity-50"
                    >
                      {accountLoading ? 'Excluindo...' : 'Excluir permanentemente'}
                    </button>
                    <button
                      type="button"
                      onClick={() => setShowDeleteConfirmation(false)}
                      className="btn-soft rounded-xl px-5 py-3 text-sm font-semibold"
                    >
                      Cancelar
                    </button>
                  </div>
                </div>
              )}
              </div>
            </div>
          </section>
        </main>
      </div>
    </div>
  )
}
