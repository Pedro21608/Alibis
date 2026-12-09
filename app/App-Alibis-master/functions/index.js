// Copyright 2026 Artur Borges de Carvalho
// SPDX-License-Identifier: Apache-2.0
const functions = require('firebase-functions');
const admin = require('firebase-admin');
const axios = require('axios');
const ffmpegPath = require('ffmpeg-static');
const fs = require('fs');
const os = require('os');
const path = require('path');
const { spawn } = require('child_process');
admin.initializeApp();

function runFfmpeg(inputPath, outputPath) {
    return new Promise((resolve, reject) => {
        const process = spawn(ffmpegPath, [
            '-y',
            '-i', inputPath,
            '-c:v', 'libx264',
            '-preset', 'veryfast',
            '-pix_fmt', 'yuv420p',
            '-c:a', 'aac',
            '-movflags', '+faststart',
            outputPath,
        ]);
        let errorOutput = '';
        process.stderr.on('data', data => { errorOutput += data.toString(); });
        process.on('error', reject);
        process.on('close', code => {
            if (code === 0) return resolve();
            reject(new Error(`FFmpeg terminou com código ${code}: ${errorOutput.slice(-1000)}`));
        });
    });
}

exports.convertEvidenceVideo = functions.firestore
    .document('evidencias/{evidenceId}')
    .onWrite(async (change, context) => {
        if (!change.after.exists) return null;
        const snapshot = change.after;
        const data = snapshot.data();
        const sourceUrl = String(data.video_url || data.videoUrl || '').trim();
        const conversionStatus = String(data.conversion_status || '');

        if (!sourceUrl || data.converted_video_url || conversionStatus === 'processing') {
            return null;
        }

        let extension = path.extname(data.file_name || data.filename || sourceUrl)
            .toLowerCase();
        const mimeType = String(data.mime_type || data.content_type || '').toLowerCase();
        const isAvi = extension === '.avi' || mimeType.includes('avi');
        if (!isAvi) return null;
        if (!extension) extension = '.avi';

        const evidenceId = context.params.evidenceId;
        const inputPath = path.join(os.tmpdir(), `${evidenceId}${extension}`);
        const outputPath = path.join(os.tmpdir(), `${evidenceId}.mp4`);

        try {
            await snapshot.ref.set({
                conversion_status: 'processing',
                conversion_error: admin.firestore.FieldValue.delete(),
            }, { merge: true });

            const response = await axios.get(sourceUrl, {
                responseType: 'arraybuffer',
                timeout: 120000,
                maxContentLength: 500 * 1024 * 1024,
            });
            fs.writeFileSync(inputPath, response.data);
            await runFfmpeg(inputPath, outputPath);

            const bucket = admin.storage().bucket();
            const storagePath = `evidencias/${evidenceId}.mp4`;
            await bucket.upload(outputPath, {
                destination: storagePath,
                metadata: { contentType: 'video/mp4' },
            });

            const [convertedUrl] = await bucket.file(storagePath).getSignedUrl({
                action: 'read',
                expires: '03-01-2500',
            });
            await snapshot.ref.set({
                converted_video_url: convertedUrl,
                conversion_status: 'ready',
            }, { merge: true });
        } catch (error) {
            console.error(`Erro ao converter evidência ${evidenceId}:`, error);
            await snapshot.ref.set({
                conversion_status: 'error',
                conversion_error: error.message,
            }, { merge: true });
        } finally {
            for (const file of [inputPath, outputPath]) {
                if (fs.existsSync(file)) fs.unlinkSync(file);
            }
        }
        return null;
    });

exports.onSosStatusChange = functions.firestore
    .document('users/{userId}')
    .onUpdate(async (change, context) => {
        const newValue = change.after.data();
        const previousValue = change.before.data();

        // Se o SOS foi ativado agora
        if (newValue.is_sos_active === true && previousValue.is_sos_active === false) {
            const userName = newValue.nome || 'Um usuário';
            const userId = context.params.userId;
            const trustedContacts = newValue.trustedContacts || [];

            if (trustedContacts.length === 0) {
                console.log(`SOS ativado para ${userId}, mas não há contatos confiáveis.`);
                return null;
            }

            // Buscar tokens FCM dos contatos confiáveis
            const tokens = [];
            const contactsSnapshots = await Promise.all(
                trustedContacts.map(contactId =>
                    admin.firestore().collection('users').doc(contactId).get()
                )
            );

            contactsSnapshots.forEach(doc => {
                if (doc.exists) {
                    const data = doc.data();
                    if (data.fcmToken) {
                        tokens.push(data.fcmToken);
                    }
                }
            });

            if (tokens.length === 0) {
                console.log('Nenhum token FCM encontrado para os contatos confiáveis.');
                return null;
            }

            const message = {
                notification: {
                    title: '🚨 ALERTA DE SOS!',
                    body: `${userName} ativou o modo de emergência. Toque para ver a localização.`,
                },
                data: {
                    click_action: 'FLUTTER_NOTIFICATION_CLICK',
                    userId: userId,
                    type: 'SOS_ALERT',
                    latitude: String(newValue.latitude),
                    longitude: String(newValue.longitude),
                },
                tokens: tokens,
            };

            try {
                const response = await admin.messaging().sendEachForMulticast(message);
                console.log(`${response.successCount} notificações enviadas com sucesso.`);
            } catch (error) {
                console.error('Erro ao enviar notificações:', error);
            }
        }
        return null;
    });
