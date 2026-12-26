// Stands in for Supabase's front door in the sandbox: passes /rest/v1 to
// PostgREST and fakes just enough of /auth/v1 for email and password sign-in.
// Every account's password is "sandbox". Never use this outside the sandbox.
import { execFileSync } from 'node:child_process';
import { createHmac, randomUUID } from 'node:crypto';
import http from 'node:http';

const secret = process.env.SANDBOX_JWT_SECRET;
const PASSWORD = 'sandbox';
const HOUR = 3600;

const encode = (value) => Buffer.from(JSON.stringify(value)).toString('base64url');
const signature = (text) => createHmac('sha256', secret).update(text).digest('base64url');

function sign(claims, seconds = 24 * HOUR) {
  const now = Math.floor(Date.now() / 1000);
  const text = `${encode({ alg: 'HS256', typ: 'JWT' })}.${encode({ iat: now, exp: now + seconds, ...claims })}`;
  return `${text}.${signature(text)}`;
}

function readToken(header) {
  const token = header?.replace(/^Bearer /, '') ?? '';
  const [head, body, sig] = token.split('.');
  if (!sig || signature(`${head}.${body}`) !== sig) return null;
  const claims = JSON.parse(Buffer.from(body, 'base64url'));
  return claims.exp > Date.now() / 1000 ? claims : null;
}

if (process.argv.includes('--print-keys')) {
  console.log(`SANDBOX_ANON_KEY=${sign({ role: 'anon' })}`);
  console.log(`SANDBOX_SERVICE_KEY=${sign({ role: 'service_role' })}`);
  process.exit(0);
}

// psql quotes :'name' safely, so values never become SQL.
function query(sql, variables = {}) {
  const flags = Object.entries(variables).flatMap(([name, value]) => ['-v', `${name}=${value}`]);
  const args = ['-h', '127.0.0.1', '-p', '54322', '-U', 'postgres', '-X', '-qAt', '-v', 'ON_ERROR_STOP=1', ...flags];
  const out = execFileSync(process.env.PSQL ?? 'psql', args, { input: sql, encoding: 'utf8' }).trim();
  return out ? JSON.parse(out) : null;
}

const USER = `json_build_object('id', id, 'email', email, 'user_metadata', raw_user_meta_data,
  'created_at', created_at, 'aud', 'authenticated', 'role', 'authenticated', 'app_metadata', json_build_object())`;
const userByEmail = (email) => query(`select ${USER} from auth.users where email = :'email'`, { email });
const userById = (id) => query(`select ${USER} from auth.users where id = :'id'::uuid`, { id });

// The refresh token is only the user id, which is fine for made-up users.
const session = (user) => ({
  access_token: sign({ sub: user.id, email: user.email, role: 'authenticated', aud: 'authenticated' }, HOUR),
  token_type: 'bearer',
  expires_in: HOUR,
  expires_at: Math.floor(Date.now() / 1000) + HOUR,
  refresh_token: user.id,
  user
});

const invalid = { code: 'invalid_credentials', error_code: 'invalid_credentials', msg: 'Invalid login credentials' };

function auth(request, url, body) {
  const path = url.pathname.replace('/auth/v1', '');
  if (path === '/token') {
    if (url.searchParams.get('grant_type') === 'refresh_token') {
      const user = userById(body.refresh_token);
      return user ? [200, session(user)] : [400, invalid];
    }
    const user = body.password === PASSWORD ? userByEmail(body.email) : null;
    return user ? [200, session(user)] : [400, invalid];
  }
  if (path === '/signup') {
    const id = randomUUID();
    const meta = JSON.stringify(body.data ?? {});
    query(`insert into auth.users (id, email, raw_user_meta_data) values (:'id', :'email', :'meta')`, {
      id,
      email: body.email,
      meta
    });
    return [200, session(userById(id))];
  }
  if (path === '/logout') return [204];
  const claims = readToken(request.headers.authorization);
  if (path === '/user') {
    const user = claims?.sub ? userById(claims.sub) : null;
    return user ? [200, user] : [401, { code: 'bad_jwt', msg: 'invalid JWT' }];
  }
  if (path.startsWith('/admin/users/') && claims?.role === 'service_role') {
    const user = userById(path.split('/').pop());
    return user ? [200, user] : [404, { msg: 'User not found' }];
  }
  return [501, { msg: `The sandbox does not fake ${path}` }];
}

const cors = (request) => ({
  'access-control-allow-origin': '*',
  'access-control-allow-methods': '*',
  'access-control-allow-headers': request.headers['access-control-request-headers'] ?? '*',
  'access-control-expose-headers': '*'
});

http
  .createServer(async (request, response) => {
    const url = new URL(request.url, 'http://127.0.0.1');
    const reply = (status, data) => {
      response.writeHead(status, { 'content-type': 'application/json', ...cors(request) });
      response.end(data === undefined ? undefined : JSON.stringify(data));
    };
    try {
      if (request.method === 'OPTIONS') return reply(204);

      if (url.pathname.startsWith('/rest/v1/')) {
        const headers = { ...request.headers, host: '127.0.0.1:54323' };
        const path = request.url.replace('/rest/v1', '');
        const upstream = http.request(
          { host: '127.0.0.1', port: 54323, path, method: request.method, headers },
          (answer) => {
            response.writeHead(answer.statusCode, { ...answer.headers, ...cors(request) });
            answer.pipe(response);
          }
        );
        upstream.on('error', () => reply(502, { message: 'PostgREST is not reachable' }));
        return request.pipe(upstream);
      }

      if (url.pathname.startsWith('/auth/v1/')) {
        let text = '';
        for await (const chunk of request) text += chunk;
        return reply(...auth(request, url, text ? JSON.parse(text) : {}));
      }

      reply(501, { message: 'The sandbox has no photo storage' });
    } catch (error) {
      console.error('[sandbox]', error.message);
      reply(500, { message: 'Sandbox error, see its output' });
    }
  })
  .listen(54321, '127.0.0.1', () =>
    console.log('Sandbox ready. Sign in as climber@, other@ or admin@example.com, password "sandbox".')
  );
