// Relays the web app's sign-in requests to Clerk (clerk.artonym.in).
//
// The web app runs on artandartist.co.in, but production Clerk lives on
// artonym.in. A browser talking to Clerk directly would send its page
// address (Origin) along with the sign-in header, which Clerk refuses, and
// its cookies would be cross-site. So the app sends Clerk requests here,
// on its own domain, and this forwards them server to server, the same
// way the phone apps talk to Clerk. Only Clerk's /v1 API is reachable.
export const config = { runtime: 'edge' };

const CLERK = 'https://clerk.artonym.in';
const SEND = ['authorization', 'content-type', 'accept', 'accept-language'];
const METHODS = ['GET', 'HEAD', 'POST', 'PATCH', 'PUT', 'DELETE'];
const RETURN = ['content-type', 'authorization', 'retry-after', 'location'];

export default async function handler(req) {
  const url = new URL(req.url);
  const path = url.searchParams.get('path') ?? '';
  // Clerk's /v1 only: no "." or ".." segment may climb out of it.
  if (
    !/^v1(\/[A-Za-z0-9_.-]+)*\/?$/.test(path) ||
    path.split('/').some((part) => /^\.+$/.test(part))
  ) {
    return new Response('Not found', { status: 404 });
  }
  if (!METHODS.includes(req.method)) {
    return new Response('Method not allowed', { status: 405 });
  }
  url.searchParams.delete('path');

  const headers = new Headers();
  for (const name of SEND) {
    const value = req.headers.get(name);
    if (value) headers.set(name, value);
  }
  headers.set('user-agent', req.headers.get('user-agent') || 'art-and-artist-web');
  const ip = req.headers.get('x-real-ip') || req.headers.get('x-forwarded-for');
  if (ip) headers.set('x-forwarded-for', ip);

  const hasBody = !['GET', 'HEAD'].includes(req.method);
  const res = await fetch(`${CLERK}/${path}${url.search}`, {
    method: req.method,
    headers,
    body: hasBody ? await req.arrayBuffer() : undefined,
    redirect: 'manual',
  });

  const out = new Headers({ 'cache-control': 'no-store' });
  for (const name of RETURN) {
    const value = res.headers.get(name);
    if (value) out.set(name, value);
  }
  return new Response(res.body, { status: res.status, headers: out });
}
