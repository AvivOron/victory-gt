import { NextRequest, NextResponse } from "next/server";
import { getServerSession } from "next-auth";
import { authOptions } from "@/lib/auth";

// Sign-in bridge for the native iOS app.
//
// The app opens this URL in ASWebAuthenticationSession (Safari's sign-in sheet).
// If there is no web session yet, we send the user to /mobile-auth, which runs the
// normal Google sign-in and comes back here. Once signed in, we hand the NextAuth
// session token to the app through its custom URL scheme. The app then sends it as
// a cookie on API calls, so every existing route keeps using getServerSession().
const APP_CALLBACK = "victorygt://auth";

function siteOrigin(req: NextRequest) {
  // NEXTAUTH_URL holds the public origin (e.g. https://www.avivo.dev/victory-gt/api/auth).
  // Prefer it over the request origin, which can be the internal Vercel domain behind a rewrite.
  try {
    if (process.env.NEXTAUTH_URL) return new URL(process.env.NEXTAUTH_URL).origin;
  } catch {
    // fall through
  }
  return req.nextUrl.origin;
}

function readSessionToken(req: NextRequest, name: string): string | null {
  const direct = req.cookies.get(name)?.value;
  if (direct) return direct;

  // NextAuth splits large tokens into name.0, name.1, ...
  const chunks = req.cookies
    .getAll()
    .filter(cookie => cookie.name.startsWith(`${name}.`))
    .sort((a, b) => Number(a.name.slice(name.length + 1)) - Number(b.name.slice(name.length + 1)));

  return chunks.length > 0 ? chunks.map(cookie => cookie.value).join("") : null;
}

export async function GET(req: NextRequest) {
  const cookieName = authOptions.cookies?.sessionToken?.name ?? "next-auth.session-token";
  const session = await getServerSession(authOptions);
  const token = readSessionToken(req, cookieName);

  if (!session?.user || !token) {
    return NextResponse.redirect(new URL("/victory-gt/mobile-auth", siteOrigin(req)));
  }

  const target = new URL(APP_CALLBACK);
  target.searchParams.set("name", cookieName);
  target.searchParams.set("token", token);

  const response = NextResponse.redirect(target);
  response.headers.set("Cache-Control", "no-store");
  return response;
}
