import { initializeApp } from "firebase/app";
import { getAuth } from "firebase/auth";
import {
  initializeFirestore,
  persistentLocalCache,
  persistentMultipleTabManager,
} from "firebase/firestore";

// Public client identifiers for the Firebase project "ghassan-messenger"
// (taken from google-services.json). These are NOT secrets; access is
// controlled by Firestore Security Rules (see firestore.rules).
// If your API key is restricted to Android only, register a Web app in the
// Firebase console and override these through VITE_FIREBASE_* variables.
const env = import.meta.env;
const firebaseConfig = {
  apiKey: env.VITE_FIREBASE_API_KEY || "AIzaSyBbjIPmQfAChalydpezlfzUl-DfWMA4j7o",
  authDomain: env.VITE_FIREBASE_AUTH_DOMAIN || "ghassan-messenger.firebaseapp.com",
  projectId: env.VITE_FIREBASE_PROJECT_ID || "ghassan-messenger",
  storageBucket: env.VITE_FIREBASE_STORAGE_BUCKET || "ghassan-messenger.firebasestorage.app",
  messagingSenderId: env.VITE_FIREBASE_SENDER_ID || "657773308851",
  appId: env.VITE_FIREBASE_APP_ID || "1:657773308851:android:2b5c03523f3661fac5b9c6",
};

export const app = initializeApp(firebaseConfig);
export const auth = getAuth(app);

function makeDb() {
  try {
    return initializeFirestore(app, {
      localCache: persistentLocalCache({ tabManager: persistentMultipleTabManager() }),
    });
  } catch {
    return initializeFirestore(app, {});
  }
}
export const db = makeDb();
