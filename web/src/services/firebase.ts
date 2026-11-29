import { initializeApp, type FirebaseApp } from 'firebase/app';
import { initializeAppCheck, ReCaptchaV3Provider } from 'firebase/app-check';
import { getAuth, signInAnonymously, type Auth } from 'firebase/auth';
import {
  getFirestore,
  initializeFirestore,
  persistentLocalCache,
  type Firestore,
} from 'firebase/firestore';
import { fetchAndActivate, getRemoteConfig, getValue } from 'firebase/remote-config';

export interface FirebaseContext {
  configured: boolean;
  app: FirebaseApp | null;
  auth: Auth | null;
  db: Firestore | null;
  cloudModelName: string;
}

const DEFAULT_CLOUD_MODEL = 'gemini-4-neon';

export async function initFirebaseContext(): Promise<FirebaseContext> {
  const apiKey = import.meta.env.VITE_FIREBASE_API_KEY as string | undefined;
  const projectId = import.meta.env.VITE_FIREBASE_PROJECT_ID as string | undefined;
  const appId = import.meta.env.VITE_FIREBASE_APP_ID as string | undefined;

  if (!apiKey || !projectId || !appId) {
    return {
      configured: false,
      app: null,
      auth: null,
      db: null,
      cloudModelName: DEFAULT_CLOUD_MODEL,
    };
  }

  if (typeof window !== 'undefined' && window.location.hostname === 'localhost') {
    (window as unknown as Record<string, unknown>).FIREBASE_APPCHECK_DEBUG_TOKEN = true;
  }

  const app = initializeApp({
    apiKey,
    authDomain: import.meta.env.VITE_FIREBASE_AUTH_DOMAIN,
    projectId,
    storageBucket: import.meta.env.VITE_FIREBASE_STORAGE_BUCKET,
    messagingSenderId: import.meta.env.VITE_FIREBASE_MESSAGING_SENDER_ID,
    appId,
  });

  const recaptchaKey = import.meta.env.VITE_RECAPTCHA_SITE_KEY as string | undefined;
  if (recaptchaKey) {
    initializeAppCheck(app, {
      provider: new ReCaptchaV3Provider(recaptchaKey),
      isTokenAutoRefreshEnabled: true,
    });
  }

  let db: Firestore;
  try {
    db = initializeFirestore(app, {
      localCache: persistentLocalCache(),
    });
  } catch {
    db = getFirestore(app);
  }

  const auth = getAuth(app);
  try {
    if (!auth.currentUser) {
      await signInAnonymously(auth);
    }
  } catch {
    // Non-fatal: demo mode still works if anonymous auth is disabled.
  }

  let cloudModelName = DEFAULT_CLOUD_MODEL;
  try {
    const rc = getRemoteConfig(app);
    rc.defaultConfig = { cloud_model_name: DEFAULT_CLOUD_MODEL };
    await fetchAndActivate(rc);
    const val = getValue(rc, 'cloud_model_name').asString().trim();
    if (val) cloudModelName = val;
  } catch {
    cloudModelName = DEFAULT_CLOUD_MODEL;
  }

  return {
    configured: true,
    app,
    auth,
    db,
    cloudModelName,
  };
}
