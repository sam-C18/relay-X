import { SosApiClient } from './api-client.js';
import { SosMapView } from './map-view.js';
import { renderSosList } from './sos-list.js';

const client = new SosApiClient();
const list = document.querySelector('#sos-list');
const statePanel = document.querySelector('#state-panel');
const count = document.querySelector('#message-count');
const map = new SosMapView(document.querySelector('#map-region'));

async function refresh() {
  statePanel.hidden = false;
  statePanel.className = 'state-panel loading';
  statePanel.textContent = 'Loading SOS messages…';
  try {
    const messages = await client.listSos();
    renderSosList(list, messages);
    map.render(messages);
    count.textContent = String(messages.length);
    statePanel.hidden = messages.length > 0;
    if (messages.length === 0) {
      statePanel.className = 'state-panel empty';
      statePanel.textContent = 'No active SOS messages.';
    }
  } catch (error) {
    list.replaceChildren();
    count.textContent = '—';
    statePanel.hidden = false;
    statePanel.className = 'state-panel error';
    statePanel.textContent = `Could not load SOS messages. ${error.message}`;
  }
}

document.querySelector('#refresh-button').addEventListener('click', refresh);
window.addEventListener('beforeunload', () => map.dispose(), { once: true });
refresh();
