"use client";

import { useEffect } from "react";
import { signIn } from "next-auth/react";

// Opened from the iOS app's sign-in sheet (via /api/mobile/session).
// Starts Google sign-in and returns to /api/mobile/session, which hands the session to the app.
function startSignIn() {
  void signIn("google", { callbackUrl: `${window.location.origin}/victory-gt/api/mobile/session` });
}

export default function MobileAuthPage() {
  useEffect(() => {
    startSignIn();
  }, []);

  return (
    <main className="flex min-h-screen flex-col items-center justify-center gap-4 bg-[#f7f8fa] p-6 text-center">
      <div className="flex h-14 w-14 items-center justify-center rounded-lg bg-[#e31837] text-2xl font-black text-white shadow-sm">
        V
      </div>
      <h1 className="text-xl font-bold text-[#171717]">מתחברים לאפליקציית ויקטורי…</h1>
      <p className="text-sm text-gray-500">אם לא הועברת אוטומטית, לחץ על הכפתור.</p>
      <button
        onClick={startSignIn}
        className="rounded-lg border border-gray-300 bg-white px-4 py-2 text-sm font-bold text-gray-800 hover:bg-gray-50"
      >
        התחברות עם Google
      </button>
    </main>
  );
}
