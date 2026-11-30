import { initializeApp, getApps } from 'firebase-admin/app';
import { getAuth } from 'firebase-admin/auth';
/** التحقق من رموز المستخدمين لا يحتاج مفتاح خدمة؛ يكفي معرّف المشروع. */
export class FirebaseTokenVerifier {
    constructor(projectId) {
        if (getApps().length === 0)
            initializeApp({ projectId });
    }
    async verify(token) {
        const decoded = await getAuth().verifyIdToken(token);
        return { uid: decoded.uid };
    }
}
