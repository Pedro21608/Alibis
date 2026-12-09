// Copyright (c) 2026 Artur Borges de Carvalho (Borges-AC)
// Licensed under the Apache License, Version 2.0. See LICENSE file in the project root.

import { useEffect, useState } from 'react'
import { auth, firestore } from './firebase'
import {
  createUserWithEmailAndPassword,
  signInWithEmailAndPassword,
  signOut,
  onAuthStateChanged,
  sendPasswordResetEmail,
  updateEmail,
  updatePassword,
  updateProfile,
  deleteUser,
  GoogleAuthProvider,
  EmailAuthProvider,
  reauthenticateWithCredential,
  reauthenticateWithPopup,
  signInWithPopup
} from 'firebase/auth'
import { doc, getDoc, setDoc, serverTimestamp, updateDoc } from 'firebase/firestore'
import triquetaClara from '../assets/triqueta_clara.png'
import triquetaEscura from '../assets/triqueta_escura.png'
import TrackingPage from './TrackingPage'
import { getFirebaseErrorMessage } from './firebaseErrors'
import { getPasswordStrength } from './passwordStrength'
import PasswordStrengthIndicator from './PasswordStrengthIndicator'
import SignOutDialog from './SignOutDialog'

const apkDownloadUrl = import.meta.env.VITE_APK_URL || 'https://github.com/Borges-AC/AlibisDownload/releases/download/v1.0.2/alibis.apk'
const emailDomains = ['@gmail.com', '@outlook.com', '@hotmail.com', '@yahoo.com', '@icloud.com']

export default function App() {
  const [theme, setTheme] = useState('light')
  const [authEmail, setAuthEmail] = useState('')
  const [authPassword, setAuthPassword] = useState('')
  const [confirmPassword, setConfirmPassword] = useState('')
  const [authMode, setAuthMode] = useState('login')
  const [authError, setAuthError] = useState('')
  const [authLoading, setAuthLoading] = useState(false)
  const [showPassword, setShowPassword] = useState(false)
  const [showConfirmPassword, setShowConfirmPassword] = useState(false)
  const [resetMessage, setResetMessage] = useState('')
  const [resetLoading, setResetLoading] = useState(false)
  const [currentUser, setCurrentUser] = useState(null)
  const [redirectToTracking, setRedirectToTracking] = useState(false)
  const [profileName, setProfileName] = useState('')
  const [settingsTab, setSettingsTab] = useState('tracking')
  const [newEmail, setNewEmail] = useState('')
  const [newPassword, setNewPassword] = useState('')
  const [newPasswordConfirmation, setNewPasswordConfirmation] = useState('')
  const [newDisplayName, setNewDisplayName] = useState('')
  const [accountMessage, setAccountMessage] = useState('')
  const [accountError, setAccountError] = useState('')
  const [accountLoading, setAccountLoading] = useState(false)
  const [showSignOutConfirmation, setShowSignOutConfirmation] = useState(false)
  const [signOutLoading, setSignOutLoading] = useState(false)
  const [currentPassword, setCurrentPassword] = useState('')
  const [feedbackVisible, setFeedbackVisible] = useState(false)
  const [feedbackType, setFeedbackType] = useState('success') // 'success' or 'error'

  useEffect(() => {
    const storedTheme = window.localStorage.getItem('theme')
    const prefersDark = window.matchMedia?.('(prefers-color-scheme: dark)').matches
    const initialTheme = storedTheme || (prefersDark ? 'dark' : 'light')

    setTheme(initialTheme)
    document.documentElement.classList.toggle('dark', initialTheme === 'dark')
  }, [])

  useEffect(() => {
    const body = document.body
    const blobs = Array.from(document.querySelectorAll('.blob'))

    const handleLoad = () => {
      body.classList.remove('reveal-init')
      body.classList.add('reveal-ready')
    }

    const handleScroll = () => {
      const offset = window.scrollY
      blobs.forEach((blob) => {
        const speed = Number(blob.dataset.speed) || 0.05
        blob.style.transform = `translateY(${offset * speed}px)`
      })
    }

    body.classList.add('reveal-init')
    window.addEventListener('load', handleLoad)
    window.addEventListener('scroll', handleScroll, { passive: true })

    handleLoad()

    return () => {
      window.removeEventListener('load', handleLoad)
      window.removeEventListener('scroll', handleScroll)
    }
  }, [])

  useEffect(() => {
    const unsubscribe = onAuthStateChanged(auth, (user) => {
      setCurrentUser(user)
    })

    return unsubscribe
  }, [])

  useEffect(() => {
    if (!currentUser) {
      return
    }

    setProfileName(currentUser.displayName || '')
    setNewEmail(currentUser.email || '')
    setNewDisplayName(currentUser.displayName || '')
    setNewPassword('')
    setNewPasswordConfirmation('')
  }, [currentUser])


  const reauthenticateUser = async () => {
    if (!auth.currentUser) {
      throw new Error('Nenhum usuário autenticado.')
    }

    const user = auth.currentUser
    const usesGoogle = user.providerData.some((provider) => provider.providerId === 'google.com')

    if (usesGoogle) {
      const provider = new GoogleAuthProvider()
      provider.setCustomParameters({ prompt: 'select_account' })
      await reauthenticateWithPopup(user, provider)
      return
    }

    if (!currentPassword) {
      throw new Error('Informe sua senha atual para confirmar a alteração.')
    }

    const credential = EmailAuthProvider.credential(user.email, currentPassword)
    await reauthenticateWithCredential(user, credential)
  }

  const handleAuthSubmit = async (event) => {
    event.preventDefault()
    setAuthError('')
    setResetMessage('')
    setAuthLoading(true)

    try {
      if (authMode === 'signup') {
        if (!getPasswordStrength(authPassword).isStrong) {
          throw new Error('A senha precisa ter pelo menos 8 caracteres, um número e um caractere especial.')
        }
        if (authPassword !== confirmPassword) {
          throw new Error('As senhas precisam coincidir.')
        }

        const credential = await createUserWithEmailAndPassword(auth, authEmail, authPassword)
        await setDoc(doc(firestore, 'users', credential.user.uid), {
          email: authEmail,
          createdAt: serverTimestamp(),
          role: 'monitoring'
        })
      } else if (authMode === 'reset') {
        setResetLoading(true)
        await sendPasswordResetEmail(auth, authEmail)
        setResetMessage('Enviamos um link de recuperação para seu email. Verifique sua caixa de entrada.')
        setAuthMode('login')
      } else {
        await signInWithEmailAndPassword(auth, authEmail, authPassword)
      }

      if (authMode !== 'reset') {
        setAuthEmail('')
        setAuthPassword('')
        setConfirmPassword('')
      }

      if (authMode !== 'reset') {
        setRedirectToTracking(true)
      }
      
      showFeedback('success')
    } catch (error) {
      setAuthError(getFirebaseErrorMessage(error, 'Não foi possível entrar. Tente novamente.'))
      showFeedback('error')
    } finally {
      setAuthLoading(false)
      setResetLoading(false)
    }
  }

  const handleGoogleSignIn = async () => {
    setAuthError('')
    setAuthLoading(true)

    try {
      const provider = new GoogleAuthProvider()
      provider.setCustomParameters({ prompt: 'select_account' })
      const credential = await signInWithPopup(auth, provider)
      setRedirectToTracking(true)
      const userRef = doc(firestore, 'users', credential.user.uid)

      try {
        const userSnapshot = await getDoc(userRef)
        if (userSnapshot.exists()) {
          await updateDoc(userRef, {
            email: credential.user.email || '',
            displayName: credential.user.displayName || ''
          })
        } else {
          await setDoc(userRef, {
          email: credential.user.email || '',
          displayName: credential.user.displayName || '',
          createdAt: serverTimestamp(),
          role: 'monitoring'
        })
        }
      } catch (error) {
        setAccountError(getFirebaseErrorMessage(error, 'Acesso realizado, mas não foi possível sincronizar os dados da conta.'))
      }

      showFeedback('success')
    } catch (error) {
      setAuthError(getFirebaseErrorMessage(error, 'Não foi possível entrar com o Google. Tente novamente.'))
      showFeedback('error')
    } finally {
      setAuthLoading(false)
    }
  }

  const handleSignOut = async () => {
    setShowSignOutConfirmation(true)
  }

  const confirmSignOut = async () => {
    setSignOutLoading(true)
    try {
      await signOut(auth)
      setRedirectToTracking(false)
      setShowSignOutConfirmation(false)
    } catch (error) {
      setAccountError(getFirebaseErrorMessage(error, 'Não foi possível sair da conta. Tente novamente.'))
      setAuthError(getFirebaseErrorMessage(error, 'Não foi possível sair da conta. Tente novamente.'))
    } finally {
      setSignOutLoading(false)
    }
  }

  const handleBackToLanding = () => {
    setRedirectToTracking(false)
  }

  const handleUpdateAccount = async (event) => {
    event.preventDefault()
    setAccountError('')
    setAccountMessage('')
    setAccountLoading(true)

    try {
      if (!auth.currentUser) {
        throw new Error('Usuário não encontrado.')
      }

      const user = auth.currentUser
      const updates = {}
      const emailChanged = newEmail && newEmail !== user.email
      const passwordChanged = Boolean(newPassword || newPasswordConfirmation)

      if (passwordChanged) {
        if (!getPasswordStrength(newPassword).isStrong) {
          throw new Error('A nova senha precisa ter pelo menos 8 caracteres, um número e um caractere especial.')
        }
        if (newPassword !== newPasswordConfirmation) {
          throw new Error('A nova senha e a confirmação precisam ser iguais.')
        }
      }

      if (newDisplayName !== user.displayName) {
        updates.displayName = newDisplayName
      }

      if (Object.keys(updates).length) {
        await updateProfile(user, updates)
      }

      if (emailChanged || passwordChanged) {
        await reauthenticateUser()
      }

      if (emailChanged) {
        await updateEmail(user, newEmail)
        await updateDoc(doc(firestore, 'users', user.uid), {
          email: newEmail
        })
      }

      if (passwordChanged) {
        await updatePassword(user, newPassword)
      }

      if (Object.keys(updates).length) {
        await updateDoc(doc(firestore, 'users', user.uid), {
          displayName: newDisplayName || user.displayName
        })
      }

      setProfileName(newDisplayName || user.displayName || '')
      setAccountMessage('Configurações atualizadas com sucesso.')
      setCurrentPassword('')
      setNewPassword('')
      setNewPasswordConfirmation('')
      showFeedback('success')
    } catch (error) {
      setAccountError(getFirebaseErrorMessage(error, 'Não foi possível salvar as configurações.'))
      showFeedback('error')
    } finally {
      setAccountLoading(false)
    }
  }

  const handleDeleteAccount = async (confirmationText) => {
    setAccountError('')
    setAccountMessage('')
    setAccountLoading(true)

    try {
      if (!auth.currentUser) {
        throw new Error('Usuário não encontrado.')
      }

      if (confirmationText !== 'EXCLUIR') {
        throw new Error('Digite EXCLUIR exatamente como aparece para confirmar a exclusão.')
      }

      await reauthenticateUser()
      await deleteUser(auth.currentUser)
      showFeedback('success')
    } catch (error) {
      setAccountError(getFirebaseErrorMessage(error, 'Não foi possível excluir a conta.'))
      showFeedback('error')
    } finally {
      setAccountLoading(false)
    }
  }

  const openLogin = () => {
    setAuthMode('login')
  }

  const openSignup = () => {
    setAuthMode('signup')
  }

  const handleGoToTracking = () => {
    setRedirectToTracking(true)
  }

  const toggleTheme = () => {
    const nextTheme = theme === 'dark' ? 'light' : 'dark'
    setTheme(nextTheme)
    document.documentElement.classList.toggle('dark', nextTheme === 'dark')
    window.localStorage.setItem('theme', nextTheme)
    showFeedback('success')
  }

  const [easyMode, setEasyMode] = useState(false)

  useEffect(() => {
    const savedEasyMode = window.localStorage.getItem('easyMode') === 'true'
    setEasyMode(savedEasyMode)
    document.body.classList.toggle('easy-mode', savedEasyMode)
  }, [])

  const toggleEasyMode = () => {
    const nextEasyMode = !easyMode
    setEasyMode(nextEasyMode)
    document.body.classList.toggle('easy-mode', nextEasyMode)
    window.localStorage.setItem('easyMode', String(nextEasyMode))
    showFeedback('success')
  }

  const logoIcon = theme === 'dark' ? triquetaEscura : triquetaClara

  const [speechSupported, setSpeechSupported] = useState(false)
  const [isReading, setIsReading] = useState(false)
  const [showAccessibilityPanel, setShowAccessibilityPanel] = useState(false)
  const [speechProgress, setSpeechProgress] = useState(0)
  const [currentSpeechTime, setCurrentSpeechTime] = useState(0)
  const [totalSpeechTime, setTotalSpeechTime] = useState(0)

  useEffect(() => {
    setSpeechSupported(typeof window !== 'undefined' && 'speechSynthesis' in window)

    return () => {
      if (typeof window !== 'undefined' && 'speechSynthesis' in window) {
        window.speechSynthesis.cancel()
      }
    }
  }, [])

  const getPageText = () => {
    const text = Array.from(document.querySelectorAll('#main-content, #auth, #app, #hardware'))
      .map((section) => section.innerText)
      .join(' ')

    return text.replace(/\s+/g, ' ').trim()
  }

  const formatTime = (seconds) => {
    const safeSeconds = Math.max(0, Math.floor(seconds || 0))
    const minutes = Math.floor(safeSeconds / 60)
    const remainder = safeSeconds % 60
    return `${minutes}:${String(remainder).padStart(2, '0')}`
  }

  const speakFromPosition = (positionRatio = 0) => {
    if (typeof window === 'undefined' || !('speechSynthesis' in window)) {
      return
    }

    const fullText = getPageText()
    if (!fullText) {
      return
    }

    const safeRatio = Math.min(1, Math.max(0, positionRatio))
    const startIndex = Math.floor(fullText.length * safeRatio)
    const textToRead = fullText.slice(startIndex).trim()

    if (!textToRead) {
      return
    }

    const estimatedDuration = Math.max(8, Math.ceil(fullText.length / 14))
    setTotalSpeechTime(estimatedDuration)

    const utterance = new SpeechSynthesisUtterance(textToRead)
    utterance.lang = 'pt-BR'
    utterance.rate = 1
    utterance.pitch = 1
    utterance.onstart = () => setIsReading(true)
    utterance.onend = () => {
      setIsReading(false)
      setSpeechProgress(1)
      setCurrentSpeechTime(estimatedDuration)
    }
    utterance.onerror = () => setIsReading(false)
    utterance.onboundary = (event) => {
      const absoluteIndex = startIndex + event.charIndex
      const nextRatio = Math.min(1, Math.max(0, absoluteIndex / fullText.length))
      setSpeechProgress(nextRatio)
      setCurrentSpeechTime(nextRatio * estimatedDuration)
    }

    window.speechSynthesis.cancel()
    window.speechSynthesis.speak(utterance)
  }

  const toggleAudioPlayback = () => {
    if (typeof window === 'undefined' || !('speechSynthesis' in window)) {
      return
    }

    if (window.speechSynthesis.speaking && !window.speechSynthesis.paused) {
      window.speechSynthesis.pause()
      setIsReading(false)
      return
    }

    if (window.speechSynthesis.paused) {
      window.speechSynthesis.resume()
      setIsReading(true)
      return
    }

    speakFromPosition(speechProgress)
  }

  const stopAudioPlayback = () => {
    if (typeof window === 'undefined' || !('speechSynthesis' in window)) {
      return
    }

    window.speechSynthesis.cancel()
    setIsReading(false)
    setSpeechProgress(0)
    setCurrentSpeechTime(0)
  }

  const handleSeek = (event) => {
    const nextRatio = Number(event.target.value) / 100
    setSpeechProgress(nextRatio)
    setCurrentSpeechTime(nextRatio * totalSpeechTime)
    speakFromPosition(nextRatio)
  }

  const playFeedbackSound = (type = 'success') => {
    try {
      const audioContext = new (window.AudioContext || window.webkitAudioContext)()
      const oscillator = audioContext.createOscillator()
      const gainNode = audioContext.createGain()

      oscillator.connect(gainNode)
      gainNode.connect(audioContext.destination)

      if (type === 'success') {
        // Duplo bip de sucesso
        oscillator.frequency.value = 800
        gainNode.gain.setValueAtTime(0.3, audioContext.currentTime)
        gainNode.gain.exponentialRampToValueAtTime(0.01, audioContext.currentTime + 0.15)
        oscillator.start(audioContext.currentTime)
        oscillator.stop(audioContext.currentTime + 0.15)

        // Segundo bip
        const osc2 = audioContext.createOscillator()
        osc2.connect(gainNode)
        osc2.frequency.value = 1000
        osc2.start(audioContext.currentTime + 0.2)
        osc2.stop(audioContext.currentTime + 0.35)
      } else if (type === 'error') {
        // Bip de erro (frequência mais baixa)
        oscillator.frequency.value = 300
        gainNode.gain.setValueAtTime(0.3, audioContext.currentTime)
        gainNode.gain.exponentialRampToValueAtTime(0.01, audioContext.currentTime + 0.3)
        oscillator.start(audioContext.currentTime)
        oscillator.stop(audioContext.currentTime + 0.3)
      }
    } catch (e) {
      // Silenciosamente ignora se Web Audio API não estiver disponível
    }
  }

  const showFeedback = (type = 'success') => {
    playFeedbackSound(type)
    setFeedbackType(type)
    setFeedbackVisible(true)
    setTimeout(() => setFeedbackVisible(false), 2000)
  }

  if (currentUser && redirectToTracking) {
    return (
      <>
        <TrackingPage
          currentUser={currentUser}
          theme={theme}
          onSignOut={handleSignOut}
          onBack={handleBackToLanding}
          profileName={profileName}
          profilePhotoUrl={currentUser.photoURL || ''}
          newEmail={newEmail}
          setNewEmail={setNewEmail}
          newDisplayName={newDisplayName}
          setNewDisplayName={setNewDisplayName}
          newPassword={newPassword}
          setNewPassword={setNewPassword}
          newPasswordConfirmation={newPasswordConfirmation}
          setNewPasswordConfirmation={setNewPasswordConfirmation}
          currentPassword={currentPassword}
          setCurrentPassword={setCurrentPassword}
          settingsTab={settingsTab}
          setSettingsTab={setSettingsTab}
          accountMessage={accountMessage}
          accountError={accountError}
          accountLoading={accountLoading}
          handleUpdateAccount={handleUpdateAccount}
          handleDeleteAccount={handleDeleteAccount}
        />
        {showSignOutConfirmation && (
          <SignOutDialog
            onCancel={() => setShowSignOutConfirmation(false)}
            onConfirm={confirmSignOut}
            loading={signOutLoading}
          />
        )}
      </>
    )
  }

  return (
    <div className="relative animate-gradient">
      <a href="#main-content" className="skip-link">Pular para o conteúdo</a>
      <p className="visually-hidden" id="site-instructions">Use Tab para navegar, Enter para abrir links e o leitor de voz para ouvir a página.</p>
      <div className="blob" aria-hidden="true" style={{ width: 420, height: 420, top: -120, left: -80, background: 'rgba(138, 5, 190, 0.45)' }} />
      <div className="blob" aria-hidden="true" style={{ width: 360, height: 360, bottom: -100, right: -90, background: 'rgba(0, 240, 180, 0.16)' }} />

      <div className="max-w-7xl mx-auto px-6 py-8">
        <header className="flex flex-wrap items-center justify-between gap-5 py-4 animate-fade-in-up" role="banner">
          <a href="#" className="flex items-center gap-3" aria-label="Logo Alibis - Segurança Digital. Clique para voltar ao início.">
            <div className="relative flex h-12 w-12 items-center justify-center overflow-hidden rounded-3xl border border-[rgba(255,255,255,0.72)] bg-[var(--surface)] shadow-sm shadow-[0_24px_70px_rgba(14,63,160,0.12)] dark:shadow-[0_24px_70px_rgba(255,255,255,0.08)] animate-logo-pulse">
              <span className="absolute inset-0 rounded-3xl border border-[rgba(255,255,255,0.72)] animate-logo-ring" aria-hidden="true" />
              <img src={logoIcon} alt="Ícone do logo Alibis - Triqueta que representa segurança em triângulos" className="relative h-9 w-9 object-contain" />
            </div>
            <div>
              <p className="text-sm uppercase tracking-[0.3em] text-secondary">Alibis</p>
              <p className="text-base font-semibold text-[var(--page-text)]">Segurança digital</p>
            </div>
          </a>

          <nav className="hidden items-center gap-8 text-sm md:flex" role="navigation" aria-label="Menu principal">
            <a href="#auth" className="nav-link text-secondary" aria-label="Ir para a área de conta">Conta</a>
            <a href="#produto" className="nav-link text-secondary" aria-label="Ir para a seção do produto">Produto</a>
            <a href="#app" className="nav-link text-secondary" aria-label="Ir para a seção do aplicativo">App</a>
            <a href="#hardware" className="nav-link text-secondary" aria-label="Ir para a seção do hardware">Hardware</a>
            <a href="#contato" className="nav-link text-secondary" aria-label="Ir para a seção de contato">Contato</a>
          </nav>

          <div className="flex flex-wrap items-center gap-3">
            <button type="button" onClick={toggleTheme} className="btn-soft px-4 py-2 rounded-lg font-medium text-sm" aria-label={`Alternar para modo ${theme === 'dark' ? 'claro' : 'escuro'}`} aria-pressed={theme === 'dark'} title={`Modo ${theme === 'dark' ? 'Claro' : 'Escuro'}`}>
              {theme === 'dark' ? 'Modo Claro' : 'Modo Escuro'}
            </button>
            <a href="#auth" onClick={currentUser ? handleGoToTracking : openLogin} className="btn-primary px-6 py-2 rounded-lg font-semibold text-sm" aria-label={currentUser ? 'Voltar ao rastreamento' : 'Entrar na sua conta com email e senha'}>{currentUser ? 'Voltar ao rastreamento' : 'Entrar'}</a>
            {!currentUser && (
              <a href="#auth" onClick={openSignup} className="btn-secondary px-6 py-2 rounded-lg font-semibold text-sm" aria-label="Criar uma nova conta de usuário">Registrar</a>
            )}
            <a href="#hardware" className="btn-soft px-4 py-2 rounded-lg font-medium text-sm" aria-label="Ir para a seção de compra de hardware de segurança">Adquirir</a>
          </div>
        </header>

        <main id="main-content" className="mt-14 grid gap-12 lg:grid-cols-[1.2fr_0.8fr] items-center" role="main" aria-labelledby="product-heading">
          <section className="space-y-8 animate-fade-in-up-delay">
            <div className="max-w-2xl space-y-6" id="produto">
              <span className="inline-flex rounded-full border border-[var(--surface-border)] bg-[var(--surface)] px-4 py-2 text-xs uppercase tracking-[0.3em] text-secondary">
                Hardware de segurança pessoal
              </span>
              <h1 id="product-heading" className="text-5xl font-semibold tracking-tight text-[var(--page-text)] md:text-6xl">
                Colar inteligente com gravação e rastreamento em tempo real.
              </h1>
              <p className="max-w-xl text-lg leading-8 text-secondary">
                Alibis é um wearable simples de usar. Ele grava áudio e vídeo e envia a localização para o celular. O app funciona em Android e iPhone e mostra tudo em tempo real no mapa.
              </p>
            </div>

            <div className="flex flex-col gap-4 sm:flex-row">
              <a href={apkDownloadUrl} download className="btn-primary inline-flex items-center justify-center text-base font-semibold px-8 py-3 rounded-xl" aria-label="Baixar o aplicativo APK para Android - salva o arquivo diretamente no seu dispositivo">Download APK</a>
              <a href="#auth" onClick={currentUser ? handleGoToTracking : openLogin} className="btn-secondary inline-flex items-center justify-center text-base px-8 py-3 rounded-xl font-semibold" aria-label={currentUser ? 'Voltar ao rastreamento' : 'Entrar na sua conta ou criar uma nova'}>{currentUser ? 'Voltar ao rastreamento' : 'Acessar Conta'}</a>
              {!currentUser && (
                <a href="#auth" onClick={openSignup} className="btn-soft inline-flex items-center justify-center text-base px-8 py-3 rounded-xl font-semibold" aria-label="Registre uma nova conta para usar o Alibis">Criar Conta</a>
              )}
              <a href="#hardware" className="btn-soft inline-flex items-center justify-center text-base px-8 py-3 rounded-xl font-semibold" aria-label="Ir para a seção de hardware para ver informações de compra">Adquirir Hardware</a>
            </div>

            <div className="grid gap-4 sm:grid-cols-3">
              <div className="rounded-3xl card-surface p-5 text-[var(--page-text)]" role="listitem" aria-label="Gravação automática">
                <p className="text-3xl font-semibold">Gravação Automática</p>
                <p className="mt-3 text-sm text-secondary">O dispositivo captura áudio e vídeo e envia diretamente para seu celular.</p>
              </div>
              <div className="rounded-3xl card-surface p-5 text-[var(--page-text)]" role="listitem" aria-label="Localização em tempo real">
                <p className="text-3xl font-semibold">Rastreamento em Tempo Real</p>
                <p className="mt-3 text-sm text-secondary">Acompanhe a localização em um mapa ao vivo via Firebase enquanto o app estiver conectado.</p>
              </div>
              <div className="rounded-3xl card-surface p-5 text-[var(--page-text)]" role="listitem" aria-label="Compatível Android e iOS">
                <p className="break-words text-2xl font-semibold leading-tight [overflow-wrap:anywhere]">Multiplataforma</p>
                <p className="mt-3 text-sm text-secondary">Use no seu telefone Android ou iPhone com integração simples ao app Alibis.</p>
              </div>
            </div>
          </section>
        </main>

        <section className="mt-16 grid gap-6 lg:grid-cols-[1.1fr_0.9fr]" id="auth" role="region" aria-labelledby="auth-heading" aria-describedby="site-instructions">
          <div className="relative overflow-hidden rounded-[2.5rem] bg-[var(--surface)] p-8 text-[var(--text-primary)] shadow-[0_40px_120px_rgba(14,63,160,0.12)] ring-1 ring-[var(--surface-border)]">
            <div className="pointer-events-none absolute inset-0 bg-[radial-gradient(circle_at_top_left,_rgba(110,163,255,0.12),_transparent_22%),radial-gradient(circle_at_bottom_right,_rgba(110,163,255,0.08),_transparent_28%)]" />
            <div className="relative space-y-8">
              <div>
                <span className="inline-flex items-center gap-2 rounded-full bg-[rgba(110,163,255,0.12)] px-4 py-2 text-xs uppercase tracking-[0.32em] text-secondary">
                  Acesso Web
                </span>
                <h3 id="auth-heading" className="mt-6 text-4xl font-semibold tracking-tight text-[var(--text-primary)]">Login e cadastro com estilo moderno</h3>
                <p className="mt-4 max-w-xl text-sm leading-7 text-secondary">
                  Entre em sua conta ou crie uma nova conexão para acessar o painel de rastreamento PC. Tudo sincronizado com o mesmo Firebase do app móvel.
                </p>
              </div>

              <div className="grid gap-4 sm:grid-cols-2">
                <div className="rounded-[2rem] border border-[var(--surface-border)] bg-[var(--panel-bg)] p-6">
                  <p className="text-xs uppercase tracking-[0.28em] text-secondary">Login rápido</p>
                  <p className="mt-3 text-xl font-semibold text-[var(--text-primary)]">Email + senha</p>
                  <p className="mt-2 text-sm leading-6 text-secondary">Acesso seguro ao painel de rastreamento.</p>
                </div>
                <div className="rounded-[2rem] border border-[var(--surface-border)] bg-[var(--panel-bg)] p-6">
                  <p className="text-xs uppercase tracking-[0.28em] text-secondary">Painel PC</p>
                  <p className="mt-3 text-xl font-semibold text-[var(--text-primary)]">Monitore em tempo real</p>
                  <p className="mt-2 text-sm leading-6 text-secondary">Veja dispositivos, alertas e histórico de conexão.</p>
                </div>
              </div>

              <div className="grid gap-4 sm:grid-cols-2">
                <div className="rounded-[2rem] bg-[var(--panel-bg)] p-6 ring-1 ring-[var(--surface-border)]">
                  <p className="text-xs uppercase tracking-[0.28em] text-secondary">Firebase</p>
                  <p className="mt-3 text-lg font-semibold text-[var(--text-primary)]">Mesmo banco do app</p>
                </div>
                <div className="rounded-[2rem] bg-[var(--panel-bg)] p-6 ring-1 ring-[var(--surface-border)]">
                  <p className="text-xs uppercase tracking-[0.28em] text-secondary">Segurança</p>
                  <p className="mt-3 text-lg font-semibold text-[var(--text-primary)]">Autenticação confiável</p>
                </div>
              </div>
            </div>
          </div>

          <div className="rounded-[2.5rem] p-1 shadow-2xl bg-[var(--surface)] ring-1 ring-[var(--surface-border)]">
            <div className="rounded-[2.5rem] bg-[var(--surface)] p-8 text-[var(--text-primary)] shadow-[0_25px_60px_rgba(14,63,160,0.12)]">
              <div className="mb-8 flex flex-col gap-4 rounded-[2rem] bg-[var(--panel-bg)] p-6 shadow-[0_20px_60px_rgba(14,63,160,0.05)] lg:flex-row lg:items-center lg:justify-between">
                <div>
                  <p className="text-sm uppercase tracking-[0.28em] text-secondary">Conta</p>
                  <h4 className="mt-3 text-2xl font-semibold text-[var(--text-primary)]">
                    {currentUser ? 'Bem-vindo de volta' : authMode === 'login' ? 'Entrar na sua conta' : 'Criar nova conta'}
                  </h4>
                </div>
                <div className="rounded-full bg-[var(--button-primary)] px-4 py-2 text-xs uppercase font-semibold text-[var(--button-text)]">
                  {currentUser ? 'Conectado' : authMode === 'login' ? 'Login' : 'Cadastro'}
                </div>
              </div>

              {currentUser ? (
                <div className="space-y-6">
                  <div className="rounded-[2rem] bg-[var(--surface)] p-6 ring-1 ring-[var(--surface-border)] dark:bg-[#0F1E37] dark:text-white dark:ring-[rgba(255,255,255,0.08)]" aria-live="polite" aria-atomic="true">
                    <div className="flex flex-col gap-4 sm:flex-row sm:items-center sm:justify-between">
                      <div>
                        <p className="text-sm uppercase tracking-[0.24em] text-secondary dark:text-[rgba(161,199,255,0.9)]">Você já está logado</p>
                        <p className="mt-3 text-lg font-semibold text-[var(--text-primary)] dark:text-white">{profileName || currentUser.email}</p>
                        <p className="mt-2 text-sm text-secondary dark:text-[rgba(161,199,255,0.8)]">Acesse o painel para rastrear e gerenciar sua conta.</p>
                      </div>
                      <div className="rounded-full bg-[var(--panel-bg)] px-4 py-2 text-sm font-semibold text-[var(--page-text)]">Logado</div>
                    </div>
                  </div>

                  <div className="grid gap-4 sm:grid-cols-2">
                    <button
                      type="button"
                      onClick={handleGoToTracking}
                      className="btn-primary w-full rounded-[1.5rem] px-6 py-4 text-base font-semibold"
                    >
                      Ir para painel
                    </button>
                    <button
                      type="button"
                      onClick={handleSignOut}
                      className="btn-soft w-full rounded-[1.5rem] px-6 py-4 text-base font-semibold"
                    >
                      Sair da conta
                    </button>
                  </div>
                </div>
              ) : (
                <form onSubmit={handleAuthSubmit} className="space-y-6">
                  <div className="grid grid-cols-2 rounded-full bg-[var(--panel-bg)] p-1">
                    <button
                      type="button"
                      onClick={() => {
                        setAuthMode('login')
                        setAuthError('')
                        setResetMessage('')
                      }}
                      className={`rounded-full px-5 py-3 text-sm font-semibold transition ${authMode === 'login' ? 'bg-[var(--button-primary)] text-[var(--button-text)] shadow-sm' : 'bg-transparent text-secondary'}`}>
                      Entrar
                    </button>
                    <button
                      type="button"
                      onClick={() => {
                        setAuthMode('signup')
                        setAuthError('')
                        setResetMessage('')
                      }}
                      className={`rounded-full px-5 py-3 text-sm font-semibold transition ${authMode === 'signup' ? 'bg-[var(--button-primary)] text-[var(--button-text)] shadow-sm' : 'bg-transparent text-secondary'}`}>
                      Criar conta
                    </button>
                  </div>

                  {authMode === 'login' && (
                    <button
                      type="button"
                      onClick={handleGoogleSignIn}
                      disabled={authLoading}
                      className="w-full rounded-[1.5rem] border border-[#174EA6] bg-[#174EA6] px-5 py-4 text-base font-semibold text-white shadow-[0_12px_28px_rgba(14,63,160,0.28)] transition hover:border-[#123F87] hover:bg-[#123F87] disabled:cursor-not-allowed disabled:opacity-60"
                    >
                      {authLoading ? 'Conectando...' : 'Continuar com o Google'}
                    </button>
                  )}

                  <div className="space-y-4">
                    <label className="block text-sm font-medium text-secondary" htmlFor="auth-email">Email</label>
                    <p id="auth-email-help" className="visually-hidden">Digite seu email para entrar ou criar uma conta.</p>
                    <input
                      id="auth-email"
                      name="email"
                      type="email"
                      value={authEmail}
                      onChange={(event) => setAuthEmail(event.target.value)}
                      className="w-full rounded-[1.5rem] border border-[var(--surface-border)] bg-[var(--surface)] px-5 py-4 text-[var(--text-primary)] outline-none transition focus:border-[var(--button-primary)] focus:ring-2 focus:ring-[rgba(110,180,255,0.24)]"
                      placeholder="seu@email.com"
                      autoComplete="email"
                      aria-describedby="auth-email-help"
                      required
                    />
                    {authMode === 'signup' && authEmail.trim() && !emailDomains.some((domain) => authEmail.toLowerCase().endsWith(domain)) && (
                      <div className="flex flex-wrap items-center gap-2 text-xs" aria-label="Sugestões de domínio de email">
                        <span className="text-secondary">Completar com:</span>
                        {emailDomains.map((domain) => (
                          <button
                            key={domain}
                            type="button"
                            onClick={() => setAuthEmail(`${authEmail.split('@')[0]}${domain}`)}
                            className="rounded-full border border-[var(--surface-border)] bg-[var(--panel-bg)] px-3 py-1.5 font-semibold text-[var(--button-primary)] transition hover:border-[var(--button-primary)]"
                          >
                            {domain}
                          </button>
                        ))}
                      </div>
                    )}
                  </div>
                  {authMode === 'login' && (
                    <div className="flex justify-end text-sm">
                      <button
                        type="button"
                        onClick={() => {
                          setAuthMode('reset')
                          setAuthError('')
                          setResetMessage('')
                          setAuthPassword('')
                          setConfirmPassword('')
                        }}
                        className="text-[var(--button-primary)] font-semibold transition hover:underline"
                      >
                        Esqueci a senha
                      </button>
                    </div>
                  )}

                  {authMode !== 'reset' ? (
                    <>
                      <div className="space-y-4">
                        <label className="block text-sm font-medium text-secondary" htmlFor="auth-password">Senha</label>
                        <p id="auth-password-help" className="visually-hidden">No cadastro, use pelo menos 8 caracteres, um número e um caractere especial.</p>
                        <div className="relative">
                          <input
                            id="auth-password"
                            name="password"
                            type={showPassword ? 'text' : 'password'}
                            value={authPassword}
                            onChange={(event) => setAuthPassword(event.target.value)}
                            className="w-full rounded-[1.5rem] border border-[var(--surface-border)] bg-[var(--surface)] px-5 py-4 pr-24 text-[var(--text-primary)] outline-none transition focus:border-[var(--button-primary)] focus:ring-2 focus:ring-[rgba(110,180,255,0.24)]"
                            placeholder={authMode === 'signup' ? '8+ caracteres, número e símbolo' : 'Sua senha'}
                            autoComplete={authMode === 'signup' ? 'new-password' : 'current-password'}
                            aria-describedby="auth-password-help"
                            required
                          />
                          <button
                            type="button"
                            onClick={() => setShowPassword((value) => !value)}
                            className="absolute right-4 top-1/2 -translate-y-1/2 rounded-full bg-[rgba(14,63,160,0.08)] px-3 py-2 text-sm font-semibold text-[var(--button-primary)] transition hover:bg-[rgba(14,63,160,0.12)]"
                          >
                            {showPassword ? 'Ocultar' : 'Mostrar'}
                          </button>
                        </div>
                        {authMode === 'signup' && <PasswordStrengthIndicator password={authPassword} />}
                      </div>

                      {authMode === 'signup' && (
                        <div className="space-y-4">
                          <label className="block text-sm font-medium text-secondary" htmlFor="auth-confirm-password">Confirmar senha</label>
                          <div className="relative">
                            <input
                              id="auth-confirm-password"
                              name="confirm-password"
                              type={showConfirmPassword ? 'text' : 'password'}
                              value={confirmPassword}
                              onChange={(event) => setConfirmPassword(event.target.value)}
                              className="w-full rounded-[1.5rem] border border-[var(--surface-border)] bg-[var(--surface)] px-5 py-4 pr-24 text-[var(--text-primary)] outline-none transition focus:border-[var(--button-primary)] focus:ring-2 focus:ring-[rgba(110,180,255,0.24)]"
                              placeholder="repita a senha"
                              autoComplete="new-password"
                              required
                            />
                            <button
                              type="button"
                              onClick={() => setShowConfirmPassword((value) => !value)}
                              className="absolute right-4 top-1/2 -translate-y-1/2 rounded-full bg-[rgba(14,63,160,0.08)] px-3 py-2 text-sm font-semibold text-[var(--button-primary)] transition hover:bg-[rgba(14,63,160,0.12)]"
                            >
                              {showConfirmPassword ? 'Ocultar' : 'Mostrar'}
                            </button>
                          </div>
                          {confirmPassword && (
                            <p className={`text-xs ${authPassword === confirmPassword ? 'text-emerald-700 dark:text-emerald-300' : 'text-red-700 dark:text-red-300'}`} role="status">
                              {authPassword === confirmPassword ? 'As senhas coincidem.' : 'As senhas ainda não coincidem.'}
                            </p>
                          )}
                        </div>
                      )}
                    </>
                  ) : (
                    <div className="rounded-3xl bg-[var(--panel-bg)] p-4 text-sm text-[var(--text-primary)]">
                      Digite seu email e enviaremos um link de recuperação para sua caixa de entrada.
                      <div className="mt-3 flex justify-end">
                        <button
                          type="button"
                          onClick={() => {
                            setAuthMode('login')
                            setAuthError('')
                            setResetMessage('')
                          }}
                          className="text-[var(--button-primary)] font-semibold transition hover:underline"
                        >
                          Voltar para login
                        </button>
                      </div>
                    </div>
                  )}

                  {authError && <p role="alert" aria-live="assertive" aria-atomic="true" className="rounded-3xl bg-[var(--message-error-bg)] px-4 py-3 text-sm text-[var(--message-error-text)]">{authError}</p>}
                  {resetMessage && <p role="status" aria-live="polite" aria-atomic="true" className="rounded-3xl bg-[var(--message-success-bg)] px-4 py-3 text-sm text-[var(--message-success-text)]">{resetMessage}</p>}

                  <button
                    type="submit"
                    disabled={authLoading || resetLoading}
                    className="btn-primary w-full rounded-[1.5rem] px-6 py-4 text-base font-semibold"
                  >
                    {authLoading || resetLoading ? 'Processando...' : authMode === 'reset' ? 'Enviar link de recuperação' : authMode === 'signup' ? 'Criar conta' : 'Entrar'}
                  </button>
                </form>
              )}
            </div>
          </div>
        </section>

        <section className="mt-16 grid gap-6 lg:grid-cols-2" id="app" role="region" aria-labelledby="app-heading" aria-describedby="site-instructions">
          <div className="rounded-[2.5rem] card-surface p-8 shadow-2xl">
            <span className="text-sm uppercase tracking-[0.24em] text-secondary">App Alibis</span>
            <h3 id="app-heading" className="mt-4 text-2xl font-semibold text-[var(--page-text)]">Compatível com Android e iOS</h3>
            <p className="mt-4 text-sm leading-7 text-secondary">
              Instale o app no celular e receba gravações, notificações e a localização do hardware em tempo real. O mapa mostra o trajeto e o status de segurança instantaneamente.
            </p>
            <div className="mt-6 flex flex-wrap gap-4">
              <a href={apkDownloadUrl} download className="btn-primary inline-flex items-center justify-center text-sm font-semibold px-6 py-2 rounded-lg" aria-label="Download do aplicativo para dispositivos Android">Android</a>
              <a href="#" className="btn-soft inline-flex items-center justify-center text-sm px-6 py-2 rounded-lg font-semibold" aria-label="Área do download para iOS - em breve">iOS (em breve)</a>
            </div>
          </div>

          <div className="rounded-[2.5rem] card-surface p-8 shadow-2xl">
            <span className="text-sm uppercase tracking-[0.24em] text-secondary">Preview</span>
            <div className="mt-6 glass panel-surface rounded-[2rem] p-6 shadow-[0_40px_120px_rgba(14,63,160,0.12)] floating">
              <div className="flex items-center justify-between rounded-3xl panel-strong p-6">
                <div>
                  <p className="text-sm uppercase tracking-[0.28em] text-secondary">Visão geral</p>
                  <h2 className="mt-2 text-3xl font-semibold text-[var(--page-text)]">Painel do app</h2>
                </div>
                <div className="rounded-3xl bg-[var(--button-primary)] px-4 py-2 text-xs font-semibold uppercase text-[var(--button-text)]">Protegido</div>
              </div>

              <div className="mt-6 space-y-6">
                <div className="rounded-3xl panel-strong p-5">
                  <p className="text-sm text-secondary">Alertas</p>
                  <p className="mt-4 text-xl font-semibold text-[var(--page-text)]">Atualizações em tempo real</p>
                </div>
                <div className="grid gap-4 sm:grid-cols-2">
                  <div className="rounded-3xl panel-strong p-5">
                    <p className="text-sm text-secondary">Dispositivos</p>
                    <p className="mt-3 text-lg font-semibold text-[var(--page-text)]">Conectados e seguros</p>
                  </div>
                  <div className="rounded-3xl panel-strong p-5">
                    <p className="text-sm text-secondary">Relatórios</p>
                    <p className="mt-3 text-lg font-semibold text-[var(--page-text)]">Dados práticos</p>
                  </div>
                </div>
              </div>
            </div>
          </div>
        </section>

        <section className="mt-20 rounded-[2.5rem] card-surface p-10 shadow-2xl" id="hardware" aria-labelledby="hardware-heading">
          <div className="grid gap-8 lg:grid-cols-3">
            <div className="space-y-3">
              <p className="text-sm uppercase tracking-[0.24em] text-secondary">Hardware wearable</p>
              <h2 id="hardware-heading" className="text-3xl font-semibold text-[var(--page-text)]">Colar de segurança pessoal com conexão ao celular</h2>
              <p className="text-secondary">Este hardware transmite áudio, vídeo e localização em tempo real para o app. Basta ter o app instalado no telefone Android ou iOS e o monitoramento acontece automaticamente via Firebase.</p>
            </div>

            <div className="grid gap-4">
              <div className="rounded-3xl panel-surface p-6">
                <p className="text-sm text-secondary">Gravação pessoal</p>
                <p className="mt-3 text-[var(--page-text)] font-semibold">Capture momentos críticos e envie ao celular imediatamente.</p>
              </div>
              <div className="rounded-3xl panel-surface p-6">
                <p className="text-sm text-secondary">Rastreamento ativo</p>
                <p className="mt-3 text-[var(--page-text)] font-semibold">Veja a localização em tempo real em um mapa integrado ao Firebase.</p>
              </div>
            </div>

            <div className="grid gap-4">
              <div className="rounded-3xl panel-surface p-6">
                <p className="text-sm text-secondary">Conexão com app</p>
                <p className="mt-3 text-[var(--page-text)] font-semibold">O hardware sincroniza com o celular e mantém todos os dados atualizados.</p>
              </div>
              <div className="rounded-3xl panel-surface p-6">
                <p className="text-sm text-secondary">Compatibilidade total</p>
                <p className="mt-3 text-[var(--page-text)] font-semibold">Funciona perfeitamente com Android e iOS, sem complicação.</p>
              </div>
            </div>
          </div>
        </section>

        <footer className="mt-20 border-t border-[var(--surface-border)] pt-8 text-secondary" role="contentinfo">
          <div className="flex flex-col gap-4 lg:flex-row lg:items-center lg:justify-between">
            <p>© 2026 Alibis. Segurança digital com inclusão e acessibilidade.</p>
            <div className="flex flex-wrap gap-4 text-sm">
              <a href="#" className="transition text-secondary hover:text-primary font-medium" aria-label="Abrir página de política de privacidade">Privacidade</a>
              <a href="#" className="transition text-secondary hover:text-primary font-medium" aria-label="Ler os termos de serviço">Termos</a>
              <a href="#" className="transition text-secondary hover:text-primary font-medium" aria-label="Contatar suporte técnico">Suporte</a>
            </div>
          </div>
        </footer>
      </div>

      {speechSupported && (
        <div className={`audio-accessibility ${showAccessibilityPanel ? 'open' : ''}`} aria-live="polite">
          <button
            type="button"
            className="audio-accessibility-toggle"
            onClick={() => setShowAccessibilityPanel((value) => !value)}
            aria-label={showAccessibilityPanel ? 'Fechar painel de acessibilidade' : 'Abrir painel de acessibilidade'}
            aria-expanded={showAccessibilityPanel}
          >
            Acessibilidade
          </button>

          <div className="audio-player-panel">
            <div className="audio-panel-actions">
              <button
                type="button"
                className="audio-play-button"
                onClick={toggleAudioPlayback}
                aria-label={isReading ? 'Pausar leitura' : 'Iniciar leitura do texto do site'}
              >
                {isReading ? '❚❚' : '▶'}
              </button>

              <div className="audio-time">{formatTime(currentSpeechTime)} / {formatTime(totalSpeechTime)}</div>

              <button
                type="button"
                className="audio-stop-button"
                onClick={stopAudioPlayback}
                aria-label="Parar leitura do texto do site"
              >
                ⏹
              </button>
            </div>

            <div className="audio-panel-actions audio-panel-secondary">
              <button type="button" className="easy-mode-button" onClick={toggleEasyMode} aria-pressed={easyMode}>
                {easyMode ? 'Modo Fácil: Ativo' : 'Modo Fácil'}
              </button>
            </div>

            <input
              type="range"
              min="0"
              max="100"
              step="1"
              value={Math.round(speechProgress * 100)}
              onChange={handleSeek}
              aria-label="Controlar a leitura do texto do site"
              className="audio-progress"
            />
          </div>
        </div>
      )}

      {feedbackVisible && (
        <div className={`fixed top-6 right-6 rounded-full px-6 py-3 font-semibold text-white animate-slide-in flex items-center gap-2 shadow-lg z-50 ${
          feedbackType === 'success' 
            ? 'bg-green-500' 
            : 'bg-red-500'
        }`} role="status" aria-live="polite">
          {feedbackType === 'success' ? (
            <>
              <span className="text-lg animate-bounce">✓</span>
              <span>Ação realizada com sucesso!</span>
            </>
          ) : (
            <>
              <span className="text-lg animate-pulse">⚠</span>
              <span>Ocorreu um erro</span>
            </>
          )}
        </div>
      )}
      {showSignOutConfirmation && (
        <SignOutDialog
          onCancel={() => setShowSignOutConfirmation(false)}
          onConfirm={confirmSignOut}
          loading={signOutLoading}
        />
      )}
    </div>
  )
}
