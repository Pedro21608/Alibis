// Copyright (c) 2026 Artur Borges de Carvalho (Borges-AC)
// Licensed under the Apache License, Version 2.0. See LICENSE file in the project root.

import { useEffect, useRef, useState } from 'react'
import { onAuthStateChanged } from 'firebase/auth'
import { collection, doc, onSnapshot, query, where, limit } from 'firebase/firestore'
import { auth, firestore } from './firebase'
import { getFirebaseErrorMessage } from './firebaseErrors'
import L from 'leaflet'
import 'leaflet/dist/leaflet.css'

export default function MapTracker() {
  const [user, setUser] = useState(null)
  const [location, setLocation] = useState(null)
  const [loading, setLoading] = useState(true)
  const [error, setError] = useState('')
  const [debugInfo, setDebugInfo] = useState(null)
  const mapRef = useRef(null)
  const markerRef = useRef(null)
  const mapSummaryId = 'map-tracker-summary'

  const parseTimestamp = (value) => {
    if (!value) return null
    if (typeof value.toDate === 'function') return value.toDate()
    if (value instanceof Date) return Number.isNaN(value.getTime()) ? null : value
    if (typeof value === 'object' && typeof value.seconds === 'number') {
      return new Date(value.seconds * 1000)
    }
    if (typeof value === 'number') {
      const date = new Date(value < 1e12 ? value * 1000 : value)
      return Number.isNaN(date.getTime()) ? null : date
    }
    if (typeof value === 'string') {
      const numericValue = Number(value)
      const date = Number.isFinite(numericValue)
        ? new Date(numericValue < 1e12 ? numericValue * 1000 : numericValue)
        : new Date(value)
      return Number.isNaN(date.getTime()) ? null : date
    }
    return null
  }

  useEffect(() => {
    const unsubscribeAuth = onAuthStateChanged(auth, (currentUser) => {
      setUser(currentUser)
    })

    return () => unsubscribeAuth()
  }, [])

  useEffect(() => {
    if (!user) {
      setLocation(null)
      setLoading(false)
      return
    }

    setLoading(true)
    setError('')

    const userDoc = doc(firestore, 'users', user.uid)
    const emailQuery = query(
      collection(firestore, 'users'),
      where('email', '==', user.email || ''),
      limit(1)
    )

    const parseLocation = (data) => {
      if (!data) return null

      const toNumber = (value) => {
        if (value == null) return null
        const num = typeof value === 'number' ? value : parseFloat(String(value).replace(/[^0-9.-]/g, ''))
        return Number.isFinite(num) ? num : null
      }

      let latitude = toNumber(data.latitude)
      let longitude = toNumber(data.longitude)
      const timestamp = parseTimestamp(data.last_update ?? data.timestamp ?? data.updatedAt)

      if (latitude == null || longitude == null) {
        const lastLocation = data.last_location || data.lastLocation || data.location
        if (typeof lastLocation === 'object' && lastLocation !== null) {
          latitude = latitude ?? toNumber(lastLocation.latitude ?? lastLocation.lat)
          longitude = longitude ?? toNumber(lastLocation.longitude ?? lastLocation.lng ?? lastLocation.lon)
        }

        if ((latitude == null || longitude == null) && typeof lastLocation === 'string') {
          const matches = lastLocation.match(/([-+]?[0-9]*\.?[0-9]+)/g)
          if (matches && matches.length >= 2) {
            latitude = latitude ?? toNumber(matches[0])
            longitude = longitude ?? toNumber(matches[1])
          }
        }
      }

      if (latitude != null && longitude != null) {
        return { latitude, longitude, timestamp }
      }

      return null
    }

    const setFromSnapshot = (snapshot, source) => {
      let data = null
      let docId = null

      if (snapshot.exists && snapshot.exists()) {
        data = snapshot.data()
        docId = snapshot.id || null
      } else if (snapshot.docs && snapshot.docs.length > 0) {
        data = snapshot.docs[0].data()
        docId = snapshot.docs[0].id
      }

      const parsed = parseLocation(data)
      const snapshotTimestamp = snapshot.updateTime?.toDate?.() || snapshot.docs?.[0]?.updateTime?.toDate?.() || null
      const locationWithTimestamp = parsed
        ? { ...parsed, timestamp: parsed.timestamp || snapshotTimestamp }
        : null
      setLocation(locationWithTimestamp)
      setDebugInfo({ source, docId, data, parsed: locationWithTimestamp })
      setLoading(false)
    }

    const unsubscribeDoc = onSnapshot(userDoc, (snapshot) => {
      if (snapshot.exists()) {
        setFromSnapshot(snapshot, 'userDoc')
      } else {
        const unsubscribeQuery = onSnapshot(emailQuery, (querySnapshot) => {
          setFromSnapshot(querySnapshot, 'emailQuery')
        }, (err) => {
          setError(getFirebaseErrorMessage(err, 'Não foi possível ler os dados de localização.'))
          setLoading(false)
        })

        return () => unsubscribeQuery()
      }
    }, (err) => {
      setError(getFirebaseErrorMessage(err, 'Não foi possível ler os dados de localização.'))
      setLoading(false)
    })

    return () => unsubscribeDoc()
  }, [user])

  useEffect(() => {
    if (!location || !mapRef.current) {
      return
    }

    const coords = [location.latitude, location.longitude]
    mapRef.current.setView(coords, 15)

    if (!markerRef.current) {
      markerRef.current = L.circleMarker(coords, {
        radius: 10,
        color: '#2563eb',
        fillColor: '#2563eb',
        fillOpacity: 0.9,
        weight: 2
      }).addTo(mapRef.current)
    } else {
      markerRef.current.setLatLng(coords)
    }
  }, [location])

  useEffect(() => {
    if (mapRef.current || !location) {
      return
    }

    mapRef.current = L.map('map-tracker', {
      center: [location.latitude, location.longitude],
      zoom: 15,
      scrollWheelZoom: false
    })

    L.tileLayer('https://{s}.tile.openstreetmap.org/{z}/{x}/{y}.png', {
      attribution: '&copy; OpenStreetMap contributors'
    }).addTo(mapRef.current)

    markerRef.current = L.circleMarker([location.latitude, location.longitude], {
      radius: 10,
      color: '#2563eb',
      fillColor: '#2563eb',
      fillOpacity: 0.9,
      weight: 2
    }).addTo(mapRef.current)

    return () => {
      if (mapRef.current) {
        mapRef.current.remove()
        mapRef.current = null
      }
    }
  }, [location])

  if (!user) {
    return (
      <div className="rounded-[2rem] bg-[var(--surface)] p-6 shadow-[0_25px_60px_rgba(14,63,160,0.12)] ring-1 ring-[var(--surface-border)]">
        <h2 className="text-xl font-semibold text-[var(--page-text)]">Rastreamento</h2>
        <p className="mt-4 text-sm text-secondary">Faça login para ver a localização do dispositivo em tempo real.</p>
      </div>
    )
  }

  return (
    <div className="rounded-[2rem] bg-[var(--surface)] p-6 shadow-[0_25px_60px_rgba(14,63,160,0.12)] ring-1 ring-[var(--surface-border)]">
      <div className="flex items-center justify-between gap-4">
        <div>
          <p className="text-xs uppercase tracking-[0.28em] text-secondary">Dispositivo</p>
          <h2 className="mt-2 text-2xl font-semibold text-[var(--page-text)]">Device 01</h2>
        </div>
        <span className="rounded-full bg-[var(--button-primary)] px-3 py-1 text-xs font-semibold text-[var(--button-text)]">Online</span>
      </div>

      {loading ? (
        <p className="mt-6 text-sm text-secondary" role="status" aria-live="polite">Carregando dados de localização...</p>
      ) : error ? (
        <p className="mt-6 rounded-3xl bg-[var(--message-error-bg)] px-4 py-3 text-sm text-[var(--message-error-text)]" role="alert" aria-live="assertive">{error}</p>
      ) : location ? (
        <>
          <div className="mt-6 grid gap-4 lg:grid-cols-3">
            <div className="rounded-[1.75rem] bg-[var(--panel-bg)] p-5">
              <p className="text-xs uppercase tracking-[0.28em] text-secondary">Latitude</p>
              <p className="mt-3 text-xl font-semibold text-[var(--page-text)]">{location.latitude}</p>
            </div>
            <div className="rounded-[1.75rem] bg-[var(--panel-bg)] p-5">
              <p className="text-xs uppercase tracking-[0.28em] text-secondary">Longitude</p>
              <p className="mt-3 text-xl font-semibold text-[var(--page-text)]">{location.longitude}</p>
            </div>
            <div className="rounded-[1.75rem] bg-[var(--panel-bg)] p-5">
              <p className="text-xs uppercase tracking-[0.28em] text-secondary">Última atualização</p>
              <p className="mt-3 text-lg font-semibold text-[var(--page-text)]">
                {location.timestamp ? location.timestamp.toLocaleString('pt-BR') : 'Sem horário registrado'}
              </p>
            </div>
          </div>

          <p id={mapSummaryId} className="mt-4 text-sm text-secondary">
            Mapa interativo centrado em latitude {location.latitude} e longitude {location.longitude}.
            {location.timestamp ? ` Última atualização em ${location.timestamp.toLocaleString('pt-BR')}.` : ' Sem horário registrado.'}
          </p>

          <div className="mt-6 h-[340px] overflow-hidden rounded-[2rem] bg-[#0F1E2F] shadow-[0_25px_60px_rgba(14,63,160,0.12)] ring-1 ring-[var(--surface-border)]">
            <div id="map-tracker" className="h-full w-full" role="region" aria-label="Mapa de rastreamento do dispositivo" aria-describedby={mapSummaryId} tabIndex={0} />
          </div>
        </>
      ) : (
        <div className="mt-6 rounded-[1.75rem] bg-[var(--panel-bg)] p-5 text-sm text-secondary" aria-live="polite">
          <p>Aguardando sinal do GPS... O dispositivo ainda não enviou localização para o banco de dados.</p>
          {debugInfo && (
            <div className="mt-4 rounded-[1.5rem] bg-[var(--surface)] p-4 text-xs text-left text-[var(--text-primary)]">
              <p className="font-semibold">Debug do Firebase:</p>
              <p>Usuário: {user?.email || 'não disponível'}</p>
              <p>UID: {user?.uid || 'não disponível'}</p>
              <p>Fonte: {debugInfo.source}</p>
              <p>ID do documento: {debugInfo.docId || 'nenhum documento encontrado'}</p>
              <p className="mt-2 font-semibold">Dados lidos:</p>
              <pre className="max-h-40 overflow-auto whitespace-pre-wrap break-words text-[var(--text-primary)]">{JSON.stringify(debugInfo.data, null, 2)}</pre>
              <p className="mt-2">Localização parseada: {debugInfo.parsed ? `${debugInfo.parsed.latitude}, ${debugInfo.parsed.longitude}` : 'não encontrada'}</p>
            </div>
          )}
        </div>
      )}
    </div>
  )
}
