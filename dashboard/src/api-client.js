const DEFAULT_API_BASE = 'http://127.0.0.1:8000/api/v1';

export class SosApiClient {
  constructor(baseUrl = globalThis.RELAYX_API_BASE_URL || DEFAULT_API_BASE) {
    this.baseUrl = baseUrl.replace(/\/$/, '');
  }

  async listSos({ signal } = {}) {
    const response = await fetch(`${this.baseUrl}/sos`, { signal });
    if (!response.ok) {
      throw new Error(`SOS API returned HTTP ${response.status}`);
    }
    const body = await response.json();
    if (!Array.isArray(body)) throw new Error('SOS API response must be a list');
    return body;
  }
}
