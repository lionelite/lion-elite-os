'use strict';

// Roblox Open Cloud client for publishing: game passes, developer products,
// place uploads (Assets API) and Luau execution. Endpoints and payloads follow
// Roblox's published OpenAPI spec (creator-docs, content/en-us/reference/cloud/openapi.json)
// and the place-publishing guide (cloud/guides/usage-place-publishing.md).
//
// The API key is only ever placed in the x-api-key header. It is never logged,
// never included in an error message, and never written to disk.

const BASE_URL = 'https://apis.roblox.com';

class OpenCloudError extends Error {
  constructor(message, { status, body } = {}) {
    super(message);
    this.name = 'OpenCloudError';
    this.status = status;
    this.body = body;
  }
}

function redact(text, apiKey) {
  if (!text) return '';
  let out = String(text).slice(0, 600);
  if (apiKey) out = out.split(apiKey).join('[redacted]');
  return out;
}

function createOpenCloud({
  apiKey,
  fetchImpl = globalThis.fetch,
  baseUrl = BASE_URL,
  retries = 3,
  backoffMs = 1500,
  pollIntervalMs = 2000,
  maxPolls = 90,
  sleep = (ms) => new Promise((resolve) => setTimeout(resolve, ms)),
} = {}) {
  if (!apiKey || !String(apiKey).trim()) {
    throw new OpenCloudError('ROBLOX_OPEN_CLOUD_API_KEY is not set');
  }
  const key = String(apiKey).trim();

  async function request(method, path, { body, headers = {}, query } = {}) {
    const url = new URL(path, baseUrl);
    for (const [k, v] of Object.entries(query || {})) {
      if (v !== undefined && v !== null && v !== '') url.searchParams.set(k, String(v));
    }
    for (let attempt = 0; ; attempt += 1) {
      const res = await fetchImpl(url.toString(), {
        method,
        headers: { 'x-api-key': key, ...headers },
        body,
      });
      const text = await res.text();
      if (res.ok) {
        if (!text) return {};
        try {
          return JSON.parse(text);
        } catch {
          throw new OpenCloudError(`${method} ${url.pathname}: response was not JSON`, { status: res.status, body: redact(text, key) });
        }
      }
      const retryable = res.status === 429 || res.status >= 500;
      if (retryable && attempt < retries) {
        await sleep(backoffMs * 2 ** attempt);
        continue;
      }
      throw new OpenCloudError(`${method} ${url.pathname} failed with ${res.status}: ${redact(text, key)}`, {
        status: res.status,
        body: redact(text, key),
      });
    }
  }

  async function listAll(path, field) {
    const items = [];
    let pageToken;
    for (let page = 0; page < 50; page += 1) {
      const data = await request('GET', path, { query: { pageSize: 100, pageToken } });
      items.push(...(data[field] || []));
      pageToken = data.nextPageToken;
      if (!pageToken) return items;
    }
    throw new OpenCloudError(`${path}: more than 50 pages; refusing to continue`);
  }

  function form(fields) {
    const fd = new FormData();
    for (const [k, v] of Object.entries(fields)) {
      if (v !== undefined && v !== null) fd.append(k, typeof v === 'string' ? v : String(v));
    }
    return fd;
  }

  async function poll(fetchState, isDone, what) {
    for (let i = 0; i < maxPolls; i += 1) {
      const state = await fetchState();
      if (isDone(state)) return state;
      await sleep(pollIntervalMs);
    }
    throw new OpenCloudError(`${what} did not finish after ${maxPolls} polls`);
  }

  return {
    listGamePasses: (universeId) =>
      listAll(`/game-passes/v1/universes/${Number(universeId)}/game-passes/creator`, 'gamePasses'),

    createGamePass: (universeId, { name, description, price, isForSale = true }) =>
      request('POST', `/game-passes/v1/universes/${Number(universeId)}/game-passes`, {
        body: form({ name, description, price, isForSale, isManagedPricingEnabled: false }),
      }),

    listDeveloperProducts: (universeId) =>
      listAll(`/developer-products/v2/universes/${Number(universeId)}/developer-products/creator`, 'developerProducts'),

    createDeveloperProduct: (universeId, { name, description, price, isForSale = true }) =>
      request('POST', `/developer-products/v2/universes/${Number(universeId)}/developer-products`, {
        body: form({ name, description, price, isForSale, isManagedPricingEnabled: false }),
      }),

    // Upload a place file. published=false saves a version without publishing it.
    async uploadPlace(placeId, fileBuffer, { published = false, fileName = 'place.rbxlx' } = {}) {
      const id = Number(placeId);
      const xml = fileName.endsWith('.rbxlx');
      const fd = new FormData();
      fd.append('request', JSON.stringify({ assetId: id, assetType: 'Place', published: Boolean(published) }));
      fd.append(
        'fileContent',
        new Blob([fileBuffer], { type: xml ? 'application/xml' : 'application/octet-stream' }),
        fileName,
      );
      const started = await request('PATCH', `/assets/v1/assets/${id}`, { body: fd });
      if (!started.path || !started.path.startsWith('operations/')) {
        throw new OpenCloudError(`place upload returned no operation: ${JSON.stringify(started).slice(0, 300)}`);
      }
      const op = await poll(() => request('GET', `/assets/v1/${started.path}`), (s) => s.done === true, 'place upload');
      if (op.error) {
        throw new OpenCloudError(`place upload failed: ${op.error.code || ''} ${op.error.message || ''}`.trim());
      }
      return {
        versionNumber: Number(op.response && op.response.revisionId),
        published: Boolean(op.response && op.response.isPublished),
      };
    },

    // Run a Luau script in a headless Roblox server loaded with a place version.
    async runLuau(universeId, placeId, versionNumber, script, { timeout = '120s' } = {}) {
      const created = await request(
        'POST',
        `/cloud/v2/universes/${Number(universeId)}/places/${Number(placeId)}/versions/${Number(versionNumber)}/luau-execution-session-tasks`,
        { body: JSON.stringify({ script, timeout }), headers: { 'content-type': 'application/json' } },
      );
      if (!created.path) throw new OpenCloudError('Luau execution returned no task path');
      const task = await poll(
        () => request('GET', `/cloud/v2/${created.path}`),
        (s) => ['COMPLETE', 'FAILED', 'CANCELLED'].includes(s.state),
        'Luau execution',
      );
      return {
        state: task.state,
        results: (task.output && task.output.results) || [],
        error: task.error || null,
      };
    },
  };
}

module.exports = { createOpenCloud, OpenCloudError, BASE_URL };
