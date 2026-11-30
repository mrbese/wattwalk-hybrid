/**
 * Firebase Web SDK bootstrap for the Wattwalk /judge filing desk: ReCaptchaEnterpriseProvider
 * App Check, persistent Firestore cache, anonymous auth, and Remote Config model lookup.
 */

import { getApp, getApps, initializeApp, type FirebaseApp } from 'firebase/app';
import { initializeAppCheck, ReCaptchaEnterpriseProvider } from 'firebase/app-check';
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
let initPromise: Promise<FirebaseContext> | null = null;
let appCheckInitialized = false;

export function initFirebaseContext(): Promise<FirebaseContext> {
  if (!initPromise) {
    initPromise = initFirebaseContextOnce();
  }
  return initPromise;
}

async function initFirebaseContextOnce(): Promise<FirebaseContext> {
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

  const app =
    getApps().length > 0
      ? getApp()
      : initializeApp({
          apiKey,
          authDomain: import.meta.env.VITE_FIREBASE_AUTH_DOMAIN,
          projectId,
          storageBucket: import.meta.env.VITE_FIREBASE_STORAGE_BUCKET,
          messagingSenderId: import.meta.env.VITE_FIREBASE_MESSAGING_SENDER_ID,
          appId,
        });

  const recaptchaKey = import.meta.env.VITE_RECAPTCHA_SITE_KEY as string | undefined;
  if (recaptchaKey && !appCheckInitialized) {
    appCheckInitialized = true;
    try {
      initializeAppCheck(app, {
        provider: new ReCaptchaEnterpriseProvider(recaptchaKey),
        isTokenAutoRefreshEnabled: true,
      });
    } catch {
      // Already initialized during HMR.
    }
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
