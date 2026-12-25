import type { RequestHandler } from './$types';

// Railway's deploy check. Deliberately touches nothing else, so a database
// outage can't stop a deploy or trigger restarts.
export const GET: RequestHandler = () => new Response('ok');
